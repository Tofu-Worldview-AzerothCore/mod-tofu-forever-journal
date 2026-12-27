/*
 * mod-forever-journal, Tofu Worldview fork: the counters of the achievements 60503 to 60513 (IDs: JournalTofuServiceGoals.h). Who may progress and how a made-up criterion is raised is JournalTofuGoals.cpp's.
 *
 * Reported: the buttons of Character Services (JournalTofuServices.cpp), and the ability and the pinned stat of Character Stats (JournalTofuStats.cpp).
 *
 * Looked at every CHECK_MS on the world thread, after the maps have updated, from READY_DELAY after the login: the kinds of nodes the character tracks, and whether it is or was on a challenge other than Progression. So what a character already has counts at its next login. The account's characters are counted once, at that point; the shelf's are in the same table.
 *
 * Hearthstones and innkeepers are seen as their spells are cast, on the map's thread.
 *
 * Released under the MIT License.
 */

#include "JournalTofuServiceGoals.h"

#include "AchievementMgr.h"
#include "AllSpellScript.h"
#include "Creature.h"
#include "DBCStores.h"
#include "DatabaseEnv.h"
#include "GameTime.h"
#include "Journal.h"
#include "JournalAccount.h"
#include "JournalTofuGoals.h"
#include "Log.h"
#include "ObjectAccessor.h"
#include "Player.h"
#include "PlayerScript.h"
#include "Spell.h"
#include "SpellInfo.h"
#include "WorldScript.h"
#include <mutex>
#include <string>
#include <unordered_map>
#include <vector>

namespace
{
    using namespace Journal;
    using namespace Journal::ServiceGoals;

    constexpr Milliseconds READY_DELAY = 5s;    // after JournalTofuGoals.cpp's login check, and after mod-tofu-node-tracking has turned tracking on
    constexpr uint32 CHECK_MS = 2000;

    constexpr uint32 HEARTHSTONE = 8690;
    constexpr uint32 BIND = 3286;               // what an innkeeper casts on who makes the inn its home
    constexpr Milliseconds TWICE_WITHIN = 60s;
    constexpr uint32 FIRST_STARTING_INNKEEPER = 900107;     // one in each of the eight starting zones
    constexpr uint32 LAST_STARTING_INNKEEPER = 900114;

    // Bits of PLAYER_TRACK_RESOURCES, 1 << (lock type - 1): herbs, ore, and fish.
    constexpr uint32 NODE_KINDS[] = { 0x2, 0x4, 0x40000 };

    // mod-challenge-modes' player settings: the challenges on offer but Progression, and the mask of finished ones.
    std::string const CHALLENGE_SETTINGS = "mod-challenge-modes";
    constexpr uint32 CHALLENGES[] = { 0, 2, 3, 6, 9, 14 };
    constexpr uint32 FINISHED_CHALLENGES = 11;

    struct Session
    {
        Milliseconds hearthstoneAt = 0ms;       // the last one, by the server's clock; 0 for none
        bool ready = false;
    };

    std::mutex sLock;
    std::unordered_map<uint32, Session> sSessions;          // by character

    bool Counts(Player* player) { return player && GetConfig().enabled && Account::Tracked(player); }

    void Raise(Player* player, uint32 achievement, uint32 to = 1)
    {
        if (!player->HasAchieved(achievement))
            Goals::RaiseTo(player, CriterionOf(achievement), to);
    }

    void Check(Player* player)
    {
        if (!player->HasAchieved(MULTI_TRACKING))
        {
            uint32 const tracked = player->GetUInt32Value(PLAYER_TRACK_RESOURCES);
            uint32 kinds = 0;
            for (uint32 kind : NODE_KINDS)
                kinds += tracked & kind ? 1 : 0;
            if (kinds >= 2)
                Raise(player, MULTI_TRACKING);
        }
        if (!player->HasAchieved(SO_IT_BEGINS))
        {
            bool taken = player->GetPlayerSetting(CHALLENGE_SETTINGS, FINISHED_CHALLENGES).value != 0;
            for (uint32 setting : CHALLENGES)
                taken = taken || player->GetPlayerSetting(CHALLENGE_SETTINGS, setting).value != 0;
            if (taken)
                Raise(player, SO_IT_BEGINS);
        }
    }

    // Waited for: altbots' sessions answer no asynchronous query.
    void MakeReady(Player* player)
    {
        if (!player->HasAchieved(TEN_CHARACTERS) || !player->HasAchieved(TWENTY_CHARACTERS))
            if (QueryResult result = CharacterDatabase.Query("SELECT COUNT(*) FROM `characters` WHERE `account` = {} AND `deleteInfos_Name` IS NULL", player->GetSession()->GetAccountId()))
            {
                uint32 const characters = uint32(result->Fetch()[0].Get<uint64>());
                Raise(player, TEN_CHARACTERS, characters);
                Raise(player, TWENTY_CHARACTERS, characters);
            }
        std::lock_guard<std::mutex> guard(sLock);
        sSessions[player->GetGUID().GetCounter()].ready = true;
    }

    class JournalTofuServiceGoalsPlayer : public PlayerScript
    {
    public:
        JournalTofuServiceGoalsPlayer() : PlayerScript("JournalTofuServiceGoalsPlayer", { PLAYERHOOK_ON_LOGIN, PLAYERHOOK_ON_LOGOUT }) { }

        void OnPlayerLogin(Player* player) override
        {
            if (Counts(player))
                player->m_Events.AddEventAtOffset([player] { MakeReady(player); }, READY_DELAY);
        }

        void OnPlayerLogout(Player* player) override
        {
            std::lock_guard<std::mutex> guard(sLock);
            sSessions.erase(player->GetGUID().GetCounter());
        }
    };

    class JournalTofuServiceGoalsSpell : public AllSpellScript
    {
    public:
        JournalTofuServiceGoalsSpell() : AllSpellScript("JournalTofuServiceGoalsSpell", { ALLSPELLHOOK_ON_CAST }) { }

        // Every finished cast of the server: the ID first.
        void OnSpellCast(Spell* spell, Unit* caster, SpellInfo const* info, bool /*skipCheck*/) override
        {
            if (!info || !caster || (info->Id != HEARTHSTONE && info->Id != BIND))
                return;
            if (info->Id == BIND)
            {
                uint32 const entry = caster->GetEntry();
                Unit* target = spell->m_targets.GetUnitTarget();
                Player* player = target ? target->ToPlayer() : nullptr;
                if (caster->GetTypeId() == TYPEID_UNIT && entry >= FIRST_STARTING_INNKEEPER && entry <= LAST_STARTING_INNKEEPER && Counts(player))
                    Raise(player, NEW_HOME);
                return;
            }
            Player* player = caster->ToPlayer();
            if (!Counts(player) || player->HasAchieved(HEARTHSTONES))
                return;
            Milliseconds const now = GameTime::GetGameTimeMS();
            Milliseconds before = 0ms;
            {
                std::lock_guard<std::mutex> guard(sLock);
                Session& session = sSessions[player->GetGUID().GetCounter()];
                before = session.hearthstoneAt;
                session.hearthstoneAt = now;
            }
            if (before != 0ms && now - before <= TWICE_WITHIN)
                Raise(player, HEARTHSTONES);
        }
    };

    class JournalTofuServiceGoalsWorld : public WorldScript
    {
    public:
        JournalTofuServiceGoalsWorld() : WorldScript("JournalTofuServiceGoalsWorld", { WORLDHOOK_ON_STARTUP, WORLDHOOK_ON_UPDATE }) { }

        void OnUpdate(uint32 diff) override
        {
            _elapsed += diff;
            if (_elapsed < CHECK_MS || !GetConfig().enabled)
                return;
            _elapsed = 0;
            std::vector<uint32> ready;
            {
                std::lock_guard<std::mutex> guard(sLock);
                for (auto const& [guid, session] : sSessions)
                    if (session.ready)
                        ready.push_back(guid);
            }
            for (uint32 guid : ready)
                if (Player* player = ObjectAccessor::FindPlayerByLowGUID(guid); player && player->IsInWorld() && !player->IsBeingTeleported())
                    Check(player);
        }

        void OnStartup() override
        {
            std::string wrong;
            auto need = [&wrong](uint32 criterion, uint32 achievement)
            {
                AchievementCriteriaEntry const* c = sAchievementCriteriaStore.LookupEntry(criterion);
                if (!sAchievementStore.LookupEntry(achievement) || !c || c->referredAchievement != achievement || c->requiredType != ACHIEVEMENT_CRITERIA_TYPE_KILL_CREATURE || c->kill_creature.creatureID != Goals::MadeUpAsset(criterion) || !sAchievementMgr->GetCriteriaDataSet(c))
                    wrong += (wrong.empty() ? "" : ", ") + std::to_string(achievement) + " (criterion " + std::to_string(criterion) + ")";
            };
            for (uint32 id = FIRST; id <= LAST; ++id)
                need(CriterionOf(id), id);
            need(STAT_PINNED_CRITERION, CRUNCHING);
            if (!wrong.empty())
                LOG_ERROR("module", "mod-forever-journal: achievements 60503 to 60513: missing or not the ones expected: {}. Those can't be earned until the achievement tables have them (the internal repo's SQL) and the server restarts.", wrong);
        }

    private:
        uint32 _elapsed = 0;
    };
}

namespace Journal::ServiceGoals
{
    void Did(Player* player, Achievement achievement)
    {
        if (Counts(player))
            Raise(player, achievement);
    }

    void OnStatPinned(Player* player)
    {
        if (Counts(player) && !player->HasAchieved(CRUNCHING))
            Goals::RaiseTo(player, STAT_PINNED_CRITERION, 1);
    }
}

void AddJournalTofuServiceGoals()
{
    new JournalTofuServiceGoalsPlayer();
    new JournalTofuServiceGoalsSpell();
    new JournalTofuServiceGoalsWorld();
}
