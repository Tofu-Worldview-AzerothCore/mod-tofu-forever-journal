/*
 * mod-forever-journal, Tofu Worldview fork: the server side of Finder & Progress, the second view of Dungeons & Raids. Addon side: addon/Journal/TofuFinder.lua. The Dungeon Finder itself is the game's own and needs nothing from here.
 *
 *   LFDL:<req>:<view C, E, A, or H> -> LFDLR:<req>:<dungeons entered in the last hour>:<how many are allowed>:<seconds until the next one is free again>:<lockouts a clearing would remove>:<may be cleared here 0/1>:<copper>:<token item>:<tokens>, LFDLD rows, LFDLE
 *       C,<character>,<class>,<team 0 Alliance, 1 Horde>,<name>                      a character of the view that has anything saved
 *       S,<character>,<instance>,<variant>,<L locked, P in progress>,<bosses down>,<bosses>,<killed, a mask by boss key>,<seconds to the reset, 0 when there is none>,<Reset Dungeons ends it 0/1>,<the character stands in it 0/1>
 *   LFDC:<req>          -> LFDCR:<req>:<done 0/1>:<what happened>, LFDCE             clears the lockouts of the asking character and of the bots in its group (mod-instance-reset)
 *
 * Locked is the core's permanent bind: a boss is down, and the run is this character's until the reset. In progress is any other bind: the character has been inside, and the same run is there when it comes back.
 *
 * The hour's dungeons are the core's own count (AccountInstancesPerHour), which it keeps private in Player. This file counts by the same rule (InstanceMap::AddPlayerToMap) since the server started and adds what the core saved in account_instance_times; a random dungeon of the Dungeon Finder never counts.
 *
 * Released under the MIT License.
 */

#include "AllMapScript.h"
#include "DatabaseEnv.h"
#include "GameTime.h"
#include "Group.h"
#include "InstanceSaveMgr.h"
#include "Journal.h"
#include "JournalTofu.h"
#include "JournalTofuInstance.h"
#include "Map.h"
#include "Player.h"
#include "QueryResult.h"
#include "StringFormat.h"
#include "World.h"
#include "WorldSession.h"
#include <algorithm>
#include <mutex>
#include <unordered_map>
#include <vector>

#if __has_include("InstanceReset.h")
#include "InstanceReset.h"
#define TOFU_JOURNAL_HAS_INSTANCE_RESET 1
#endif

namespace
{
    using namespace Journal;

    using Times = std::unordered_map<uint32, time_t>; // instance id -> when it counts no more

    std::mutex sTimesLock; // maps are updated on threads of their own
    std::unordered_map<uint32, Times> sTimes; // by account

    class JournalTofuFinderMaps : public AllMapScript
    {
    public:
        JournalTofuFinderMaps() : AllMapScript("JournalTofuFinderMaps", { ALLMAPHOOK_ON_PLAYER_ENTER_ALL }) { }

        void OnPlayerEnterAll(Map* map, Player* player) override
        {
            if (!map->IsDungeon() || IsBot(player))
                return;
            Group const* group = player->GetGroup();
            if (group && group->isLFGGroup() && group->IsLfgRandomInstance())
                return;
            std::lock_guard<std::mutex> const guard(sTimesLock);
            sTimes[player->GetSession()->GetAccountId()].try_emplace(map->GetInstanceId(), GameTime::GetGameTime().count() + HOUR);
        }
    };

    struct Hour
    {
        uint32 used = 0;
        uint32 next = 0; // seconds until the first of them counts no more
    };

    Hour HourOf(uint32 account, Times times, time_t now)
    {
        {
            std::lock_guard<std::mutex> const guard(sTimesLock);
            Times& own = sTimes[account];
            std::erase_if(own, [now](auto const& entry) { return entry.second < now; });
            for (auto const& [instance, until] : own)
                times[instance] = until;
        }
        Hour hour;
        for (auto const& [instance, until] : times)
            if (until > now)
            {
                uint32 const left = uint32(until - now);
                hour.next = hour.used ? std::min(hour.next, left) : left;
                ++hour.used;
            }
        return hour;
    }

    struct Someone
    {
        uint32 guid = 0;
        std::string name;
        uint8 cls = 0;
        TeamId team = TEAM_ALLIANCE;
    };

    void AppendRuns(std::vector<std::string>& rows, Someone const& who, Player const* online, time_t now)
    {
        ObjectGuid const guid = ObjectGuid::Create<HighGuid::Player>(who.guid);
        std::vector<std::string> own;
        for (uint8 d = 0; d < MAX_DIFFICULTY; ++d)
            for (auto const& [map, bind] : sInstanceSaveMgr->PlayerGetBoundInstances(guid, Difficulty(d)))
            {
                InstanceSave const* save = bind.save;
                if (!save)
                    continue;
                time_t reset = bind.extended ? save->GetExtendedResetTime() : save->GetResetTime();
                if (!reset && !save->CanReset())
                    reset = sInstanceSaveMgr->GetResetTimeFor(map, Difficulty(d));
                bool const inside = online && online->GetMapId() == map && online->GetInstanceId() == save->GetInstanceId();
                for (Index::SavedRun const& run : Index::SavedRuns(map, d, save->GetCompletedEncounterMask()))
                    own.push_back(Acore::StringFormat("S,{},{},{},{},{},{},{},{},{},{}", who.guid, run.instance, run.variant, bind.perm ? 'L' : 'P', run.down, run.bosses, run.killed,
                        reset > now ? uint32(reset - now) : 0, save->CanReset() ? 1 : 0, inside ? 1 : 0));
            }
        if (own.empty())
            return;
        rows.push_back(Acore::StringFormat("C,{},{},{},{}", who.guid, who.cls, uint32(who.team), Escape(who.name, 30)));
        rows.insert(rows.end(), own.begin(), own.end());
    }

    void Answer(Player* player, std::string const& req, std::vector<Someone> const& roster, Times const& saved)
    {
        time_t const now = GameTime::GetGameTime().count();
        std::vector<std::string> rows;
        for (Someone const& who : roster)
            AppendRuns(rows, who, who.guid == player->GetGUID().GetCounter() ? player : nullptr, now);

        uint32 clearable = 0, copper = 0, item = 0, items = 0;
        bool possible = false;
#ifdef TOFU_JOURNAL_HAS_INSTANCE_RESET
        if (InstanceReset::Enabled())
        {
            InstanceReset::Price const price = InstanceReset::CurrentPrice();
            possible = true;
            clearable = InstanceReset::Clearable(player);
            copper = price.copper;
            item = price.item;
            items = price.items;
        }
#endif
        Hour const hour = HourOf(player->GetSession()->GetAccountId(), saved, now);
        Send(player, Acore::StringFormat("LFDLR:{}:{}:{}:{}:{}:{}:{}:{}:{}", req, hour.used, sWorld->getIntConfig(CONFIG_MAX_INSTANCES_PER_HOUR), hour.next, clearable, possible ? 1 : 0, copper, item, items));
        SendRows(player, "LFDLD:" + req, rows);
        Send(player, "LFDLE:" + req);
    }

    void HandleList(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        char const view = args.size() > 2 && args[2].size() == 1 ? args[2][0] : 'C';
        WorldSession* session = player->GetSession();
        ObjectGuid const me = player->GetGUID();
        // The characters, and in the same answer what the core saved of the hour (its rows have no name).
        session->GetQueryProcessor().AddCallback(CharacterDatabase.AsyncQuery(Acore::StringFormat(
            "SELECT CAST(0 AS UNSIGNED), CAST(`guid` AS UNSIGNED), `name`, CAST(`race` AS UNSIGNED), CAST(`class` AS UNSIGNED) FROM `characters` WHERE `account` = {0} AND `deleteInfos_Name` IS NULL "
            "UNION ALL SELECT CAST(1 AS UNSIGNED), CAST(`instanceId` AS UNSIGNED), '', CAST(`releaseTime` AS UNSIGNED), CAST(0 AS UNSIGNED) FROM `account_instance_times` WHERE `accountId` = {0}",
            session->GetAccountId())).WithCallback([session, me, req, view](QueryResult result)
        {
            Player* player = session->GetPlayer();
            if (!player || player->GetGUID() != me)
                return;
            std::vector<Someone> roster;
            Times saved;
            if (result)
                do
                {
                    Field* f = result->Fetch();
                    uint32 const id = uint32(f[1].Get<uint64>());
                    uint64 const value = f[3].Get<uint64>();
                    if (f[0].Get<uint64>())
                    {
                        saved[id] = time_t(value);
                        continue;
                    }
                    Someone who{ id, f[2].Get<std::string>(), uint8(f[4].Get<uint64>()), Player::TeamIdForRace(uint8(value)) };
                    bool const mine = id == me.GetCounter();
                    if (view == 'E' || (view == 'A' && who.team == TEAM_ALLIANCE) || (view == 'H' && who.team == TEAM_HORDE) || (view == 'C' && mine))
                        roster.insert(mine ? roster.begin() : roster.end(), std::move(who)); // the one that asks first
                } while (result->NextRow());
            Answer(player, req, roster, saved);
        }));
    }

    void HandleClear(Player* player, std::string const& req)
    {
        std::string message = "Lockouts can't be cleared on this realm.";
        bool done = false;
#ifdef TOFU_JOURNAL_HAS_INSTANCE_RESET
        done = InstanceReset::Clear(player, message);
#endif
        Send(player, Acore::StringFormat("LFDCR:{}:{}:{}", req, done ? 1 : 0, Escape(message, 120)));
        Send(player, "LFDCE:" + req);
    }
}

void AddJournalTofuRedirect()
{
    new JournalTofuFinderMaps();
    Journal::RegisterCommand("LFD", [](Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& args)
    {
        if (command == "LFDL")
            HandleList(player, req, args);
        else if (command == "LFDC")
            HandleClear(player, req);
        else
            Journal::SendError(player, req, "bad");
    }, 1.0f);
}
