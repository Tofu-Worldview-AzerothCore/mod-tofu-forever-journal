/*
 * mod-forever-journal, Tofu Worldview fork: what the client isn't told about the characters of the player's guild, friends list, and ignore list, for the Guild page (addon side: TofuGuild.lua, claude/cj/character.md). A name, a note, and a rank are the client's own.
 *
 *   PPL:<req>:<G guild, F friends, I ignored> -> PPLR:<req>:<rows>, PPLD rows, PPLE
 *       <race>,<class>,<gender>,<level>,<average item level of what is worn, 0 for nothing>,<seconds since the logout, 0 while online>,<flags>,<zone's name>,<name>
 *       flags: 1 on the player's account, 2 on an account that shares its characters with it (mod-tofubots-adjustments), 4 on a game master's account, 8 online as far as the player may see
 *
 * Only these three lists of the asking character are ever answered, and no account's name or ID.
 *
 * Released under the MIT License.
 */

#include "DatabaseEnv.h"
#include "GameTime.h"
#include "Journal.h"
#include "JournalShared.h"
#include "JournalTofu.h"
#include "ObjectAccessor.h"
#include "Player.h"
#include "QueryResult.h"
#include "Realm.h"
#include "StringFormat.h"
#include "World.h"
#include "WorldSession.h"
#include <algorithm>
#include <memory>
#include <unordered_set>
#include <vector>

#if __has_include("TofuFamily.h")
#include "TofuFamily.h"
#define TOFU_PEOPLE_HAS_FAMILY 1
#endif

namespace
{
    using namespace Journal;

    enum Flags : uint32
    {
        FLAG_MINE = 1,
        FLAG_SHARED = 2,
        FLAG_ADMIN = 4,
        FLAG_ONLINE = 8,
    };

    struct Person
    {
        uint32 guid = 0;
        uint32 account = 0;
        std::string name;
        uint32 race = 0;
        uint32 cls = 0;
        uint32 gender = 0;
        uint32 level = 0;
        uint32 zone = 0;
        uint32 away = 0;
        uint32 itemLevel = 0;
        uint32 flags = 0;
    };

    // Whether two accounts may use each other's characters.
    bool Shares([[maybe_unused]] uint32 account, [[maybe_unused]] uint32 other)
    {
#ifdef TOFU_PEOPLE_HAS_FAMILY
        return TofuFamily::Shares(account, other);
#else
        return false;
#endif
    }

    // The join that keeps the characters `c` of one list, or an empty text for a list there is none of.
    std::string ListJoin(Player* player, std::string_view list)
    {
        if (list == "G" && player->GetGuildId())
            return Acore::StringFormat("JOIN `guild_member` l ON l.`guid` = c.`guid` AND l.`guildid` = {}", player->GetGuildId());
        if (list == "F" || list == "I")
            return Acore::StringFormat("JOIN `character_social` l ON l.`friend` = c.`guid` AND l.`guid` = {} AND (l.`flags` & {}) <> 0", player->GetGUID().GetCounter(), list == "F" ? 1 : 2);
        return "";
    }

    void HandlePeople(Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& args)
    {
        std::string const join = command == "PPL" && args.size() > 2 ? ListJoin(player, args[2]) : "";
        if (join.empty())
        {
            SendError(player, req, "bad request");
            return;
        }

        WorldSession* session = player->GetSession();
        ObjectGuid const asked = player->GetGUID();
        auto people = std::make_shared<std::vector<Person>>();
        auto current = [session, asked]() -> Player*
        {
            Player* viewer = session->GetPlayer();
            return viewer && viewer->GetGUID() == asked && viewer->IsInWorld() ? viewer : nullptr;
        };

        session->GetQueryProcessor().AddCallback(CharacterDatabase.AsyncQuery(Acore::StringFormat("SELECT CAST(c.`guid` AS UNSIGNED), CAST(c.`account` AS UNSIGNED), c.`name`, CAST(c.`race` AS UNSIGNED), CAST(c.`class` AS UNSIGNED), CAST(c.`gender` AS UNSIGNED), CAST(c.`level` AS UNSIGNED), CAST(c.`zone` AS UNSIGNED), CAST(c.`logout_time` AS UNSIGNED) FROM `characters` c {} WHERE c.`deleteInfos_Name` IS NULL", join))
            .WithChainingCallback([people, current](QueryCallback& next, QueryResult result)
            {
                Player* viewer = current();
                if (!viewer)
                    return;
                uint32 const account = viewer->GetSession()->GetAccountId();
                uint32 const now = uint32(GameTime::GetGameTime().count());
                if (result)
                    do
                    {
                        Field* f = result->Fetch();
                        Person p;
                        p.guid = uint32(f[0].Get<uint64>());
                        p.account = uint32(f[1].Get<uint64>());
                        p.name = f[2].Get<std::string>();
                        p.race = uint32(f[3].Get<uint64>());
                        p.cls = uint32(f[4].Get<uint64>());
                        p.gender = uint32(f[5].Get<uint64>());
                        p.level = uint32(f[6].Get<uint64>());
                        p.zone = uint32(f[7].Get<uint64>());
                        uint32 const logout = uint32(f[8].Get<uint64>());
                        p.away = now > logout ? now - logout : 1;
                        p.flags = p.account == account ? FLAG_MINE : Shares(account, p.account) ? FLAG_SHARED : 0;
                        people->push_back(std::move(p));
                    } while (result->NextRow());
                next.SetNextQuery(LoginDatabase.AsyncQuery(Acore::StringFormat("SELECT CAST(`id` AS UNSIGNED) FROM `account_access` WHERE `gmlevel` >= {} AND `RealmID` IN (-1, {})", uint32(SEC_GAMEMASTER), realm.Id.Realm)));
            })
            .WithChainingCallback([people, current](QueryCallback& next, QueryResult result)
            {
                Player* viewer = current();
                if (!viewer)
                    return;
                std::unordered_set<uint32> admins;
                if (result)
                    do
                        admins.insert(uint32(result->Fetch()[0].Get<uint64>()));
                    while (result->NextRow());
                std::vector<uint32> offline;
                for (Person& p : *people)
                {
                    if (admins.count(p.account))
                        p.flags |= FLAG_ADMIN;
                    // What the server holds of somebody online is newer than their last save. A hidden game master is as offline as in the game's own lists.
                    Player* here = ObjectAccessor::FindPlayerByLowGUID(p.guid);
                    if (!here || !here->IsVisibleGloballyFor(viewer))
                    {
                        offline.push_back(p.guid);
                        continue;
                    }
                    p.flags |= FLAG_ONLINE;
                    p.away = 0;
                    p.level = here->GetLevel();
                    p.zone = here->GetZoneId();
                    // This can run on the viewer's map thread, where only the gear of characters on the same map is safe to read. Everybody else's comes from their last save.
                    if (here->FindMap() == viewer->FindMap())
                        p.itemLevel = Shared::WornItemLevel(here);
                    else
                        offline.push_back(p.guid);
                }
                next.SetNextQuery(CharacterDatabase.AsyncQuery(Shared::WornItemsQuery(offline)));
            })
            .WithCallback([people, current, req](QueryResult result)
            {
                Player* viewer = current();
                if (!viewer)
                    return;
                std::unordered_map<uint32, uint32> const levels = Shared::WornItemLevels(result);
                std::vector<std::string> rows;
                for (Person const& p : *people)
                {
                    auto const saved = levels.find(p.guid);
                    rows.push_back(Acore::StringFormat("{},{},{},{},{},{},{},{},{}", p.race, p.cls, p.gender, p.level, saved != levels.end() ? saved->second : p.itemLevel, p.away, p.flags, Escape(p.zone ? Index::AreaName(p.zone) : "", 40), Escape(p.name, 40)));
                }
                Send(viewer, "PPLR:" + req + ":" + std::to_string(rows.size()));
                SendRows(viewer, "PPLD:" + req, rows);
                Send(viewer, "PPLE:" + req);
            }));
    }
}

void AddJournalTofuPeople()
{
    Journal::RegisterCommand("PPL", HandlePeople, 3.0f);
}
