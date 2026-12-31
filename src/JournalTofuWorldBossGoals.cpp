/*
 * mod-forever-journal, Tofu Worldview fork: counts the world bosses killed at the level of their time (JournalTofuWorldBossGoals.h).
 *
 * Released under the MIT License.
 */

#include "JournalTofuWorldBossGoals.h"
#include "JournalTofuDungeons.h"
#include "JournalTofuGoals.h"
#include "Creature.h"
#include "DBCStores.h"
#include "GameTime.h"
#include "Group.h"
#include "Log.h"
#include "Player.h"
#include "PlayerScript.h"
#include "ThreatManager.h"
#include "UnitScript.h"
#include "WorldScript.h"
#include <algorithm>

namespace
{
    using namespace Journal;

    // On the boss, so only its map's thread touches it. It lasts from the first hit to the kill or the reset.
    struct Pull : public DataMap::Base
    {
        uint8 highest = 0;
        Milliseconds looked = 0ms;
    };

    constexpr char const* PULL = "tofuWorldBossPull";
    constexpr Milliseconds EVERY = 1s; // how often everyone in the fight is looked at

    void See(Pull& pull, Player const* player)
    {
        if (player && !player->IsGameMaster())
            pull.highest = std::max(pull.highest, player->GetLevel());
    }

    // The player and the whole group, wherever its members are.
    void SeeGroup(Pull& pull, Player* player)
    {
        See(pull, player);
        if (Group* group = player->GetGroup())
            for (GroupReference* itr = group->GetFirstMember(); itr; itr = itr->next())
                See(pull, itr->GetSource());
    }

    class JournalTofuWorldBossGoalsUnit : public UnitScript
    {
    public:
        JournalTofuWorldBossGoalsUnit() : UnitScript("JournalTofuWorldBossGoalsUnit", true, { UNITHOOK_ON_DAMAGE, UNITHOOK_ON_UNIT_ENTER_EVADE_MODE }) { }

        void OnDamage(Unit* attacker, Unit* victim, uint32& /*damage*/) override
        {
            // Map threads, for every hit on the server: the cheap tests first.
            if (!victim || !victim->IsCreature() || !WorldBossGoals::Find(victim->GetEntry()))
                return;
            Pull& pull = *victim->CustomData.GetDefault<Pull>(PULL);
            if (attacker)
                See(pull, attacker->GetCharmerOrOwnerPlayerOrPlayerItself());
            Milliseconds const now = GameTime::GetGameTimeMS();
            if (pull.looked != 0ms && now < pull.looked + EVERY)
                return;
            pull.looked = now;
            // Whoever heals or helps someone in the fight is on the list too.
            for (ThreatReference const* ref : victim->GetThreatMgr().GetUnsortedThreatList())
                if (Player* player = ref->GetVictim()->GetCharmerOrOwnerPlayerOrPlayerItself())
                    SeeGroup(pull, player);
        }

        void OnUnitEnterEvadeMode(Unit* unit, uint8 /*evadeReason*/) override
        {
            if (unit->IsCreature() && WorldBossGoals::Find(unit->GetEntry()))
                unit->CustomData.Erase(PULL);
        }
    };

    class JournalTofuWorldBossGoalsPlayer : public PlayerScript
    {
    public:
        JournalTofuWorldBossGoalsPlayer() : PlayerScript("JournalTofuWorldBossGoalsPlayer", { PLAYERHOOK_ON_CREATURE_KILL_CREDIT }) { }

        // The credited player and every group member that gets the kill credit, as KillRewarder gives it (JournalTofuBounty.cpp has the same).
        void OnPlayerCreatureKillCredit(Player* player, Creature* killed) override
        {
            if (!player || !killed)
                return;
            WorldBossGoals::Boss const* boss = WorldBossGoals::Find(killed->GetEntry());
            if (!boss)
                return;
            Pull& pull = *killed->CustomData.GetDefault<Pull>(PULL);
            SeeGroup(pull, player);
            uint8 const highest = pull.highest;
            killed->CustomData.Erase(PULL); // the creature comes back as the same object
            if (!WorldBossGoals::Allows(killed->GetLevel(), highest))
                return;

            auto credit = [boss](Player* who)
            {
                for (uint32 criterion : { boss->set, boss->all })
                    if (criterion)
                        who->UpdateAchievementCriteria(ACHIEVEMENT_CRITERIA_TYPE_KILL_CREATURE, Goals::MadeUpAsset(criterion), 1);
            };
            Group* group = player->GetGroup();
            if (!group)
            {
                credit(player);
                return;
            }
            for (GroupReference* itr = group->GetFirstMember(); itr; itr = itr->next())
            {
                Player* member = itr->GetSource();
                if (!member || !member->IsInMap(killed) || (member != player && !member->IsAtGroupRewardDistance(killed)) || (!member->IsAlive() && member->GetCorpse()))
                    continue;
                credit(member);
            }
        }
    };

    class JournalTofuWorldBossGoalsWorld : public WorldScript
    {
    public:
        JournalTofuWorldBossGoalsWorld() : WorldScript("JournalTofuWorldBossGoalsWorld", { WORLDHOOK_ON_STARTUP }) { }

        // The criteria are rows of the internal repo: one that moved would count nothing, and no one would see it.
        void OnStartup() override
        {
            for (WorldBossGoals::Boss const& b : WorldBossGoals::BOSSES)
                for (uint32 criterion : { b.set, b.all })
                {
                    AchievementCriteriaEntry const* c = criterion ? sAchievementCriteriaStore.LookupEntry(criterion) : nullptr;
                    if (criterion && (!c || c->referredAchievement < WorldBossGoals::AZEROTH || c->referredAchievement > WorldBossGoals::ALL || c->requiredType != ACHIEVEMENT_CRITERIA_TYPE_KILL_CREATURE || c->kill_creature.creatureID != Goals::MadeUpAsset(criterion)))
                        LOG_ERROR("module", "mod-forever-journal: achievement criterion {} (world boss {}) is not the world boss achievements' (sql/db_world/tofu_2026_12_24_01_achievement_overhaul.sql): that kill counts for nothing", criterion, b.creature);
                }
        }
    };
}

static_assert(Journal::Dungeons::Is(Journal::WorldBossGoals::AZEROTH) && Journal::Dungeons::Is(Journal::WorldBossGoals::ALL), "the guard against random bots is JournalTofuDungeons.cpp's");

void AddJournalTofuWorldBossGoals()
{
    new JournalTofuWorldBossGoalsUnit();
    new JournalTofuWorldBossGoalsPlayer();
    new JournalTofuWorldBossGoalsWorld();
}
