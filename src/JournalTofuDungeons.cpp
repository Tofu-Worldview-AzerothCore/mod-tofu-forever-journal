/*
 * mod-forever-journal, Tofu Worldview fork: what the core leaves out of the dungeon and raid achievements (JournalTofuDungeons.h): random and addclass bots earn none of them, a normal and a heroic kill are told apart, the encounters without an ordinary kill count, and the final bosses killed with no deaths or in time.
 *
 * Released under the MIT License.
 */

#include "JournalTofuDungeons.h"
#include "JournalAccount.h"
#include "JournalTofuGoals.h"
#include "JournalTofuWorldBossGoals.h"
#include "AchievementMgr.h"
#include "AchievementScript.h"
#include "AllMapScript.h"
#include "Creature.h"
#include "DatabaseEnv.h"
#include "DBCStores.h"
#include "GlobalScript.h"
#include "Log.h"
#include "Map.h"
#include "Player.h"
#include "UnitScript.h"
#include "WorldScript.h"
#include <algorithm>
#include <iterator>
#include <mutex>
#include <unordered_map>
#include <vector>

namespace
{
    using namespace Journal;

    // Everyone in the instance, on the map's own thread. A criterion of quantity 1 takes no second kill.
    void Credit(Map* map, uint32 criterion)
    {
        map->DoForAllPlayers([criterion](Player* player)
        {
            player->UpdateAchievementCriteria(ACHIEVEMENT_CRITERIA_TYPE_KILL_CREATURE, Goals::MadeUpAsset(criterion), 1);
        });
    }

    // ---- one visit: everything since the instance began ---------------------------------------------

    struct Visit
    {
        uint8 highest = 0; // the highest level that came in
        bool died = false;
    };

    std::mutex sVisitLock; // map threads
    std::unordered_map<uint32, Visit> sVisits; // by instance ID

    Visit VisitOf(uint32 instance)
    {
        std::lock_guard<std::mutex> guard(sVisitLock);
        auto itr = sVisits.find(instance);
        return itr != sVisits.end() ? itr->second : Visit();
    }

    // Kept in the database too, because a raid's lockout outlives a restart. Written only when something changes.
    void Note(uint32 instance, uint8 level, bool died)
    {
        Visit now;
        {
            std::lock_guard<std::mutex> guard(sVisitLock);
            Visit& v = sVisits[instance];
            if (level <= v.highest && (!died || v.died))
                return;
            v.highest = std::max(v.highest, level);
            v.died |= died;
            now = v;
        }
        CharacterDatabase.Execute("REPLACE INTO `mod_forever_journal_tofu_dungeon_visit` (`instance`, `highest`, `died`) VALUES ({}, {}, {})", instance, uint32(now.highest), uint32(now.died));
    }

    // A death that the fight itself forces on someone is not counted: no group could avoid it.
    bool IsForced(Unit* unit, Unit* killer)
    {
        switch (unit->GetMapId())
        {
            case 469: return killer == unit; // Vaelastrasz: Burning Adrenaline ends in the target killing itself
            case 564: return !killer;        // Teron Gorefiend: the end of a Shadow of Death ghost
            case 631: return killer && killer->GetEntry() == 36597 && killer->HealthBelowPct(11); // the Lich King's Fury of Frostmourne, which kills everyone at 10%
            default: return false;
        }
    }

    // ---- one fight with a final boss: its clock ------------------------------------------------------

    constexpr uint32 NOBODY_FIGHTS = 5 * IN_MILLISECONDS;
    constexpr uint32 BOSS_IS_QUIET = 15 * IN_MILLISECONDS;

    struct Fight
    {
        uint32 final = 0;
        uint32 elapsed = 0;
        uint32 idle = 0;  // since anyone on the map fought
        uint32 quiet = 0; // since the boss or a part of it fought
        uint8 highest = 0;
        std::vector<ObjectGuid> creatures;
        std::vector<uint32> dead; // entries
    };

    struct Fights : public DataMap::Base
    {
        std::vector<Fight> list;
    };

    constexpr char const* FIGHTS = "tofuFights"; // on the map, so only its own thread touches it

    Fight* FightOf(Map* map, uint32 final)
    {
        if (Fights* fights = map->CustomData.Get<Fights>(FIGHTS))
            for (Fight& f : fights->list)
                if (f.final == final)
                    return &f;
        return nullptr;
    }

    // The players of a map without its game masters.
    template <typename F>
    void ForPlayers(Map* map, F&& f)
    {
        for (MapReference const& ref : map->GetPlayers())
            if (Player* player = ref.GetSource())
                if (!player->IsGameMaster())
                    f(player);
    }

    // Returns false once the fight is over.
    bool Tick(Map* map, Fight& fight, uint32 diff)
    {
        bool fighting = false, open = false, control = false, anyone = false;
        for (ObjectGuid const& guid : fight.creatures)
            if (Creature* creature = map->GetCreature(guid))
                if (creature->IsAlive() && creature->IsInCombat())
                {
                    fighting = true;
                    open |= !creature->HasUnitFlag(UnitFlags(UNIT_FLAG_NON_ATTACKABLE | UNIT_FLAG_NOT_SELECTABLE | UNIT_FLAG_IMMUNE_TO_PC));
                }
        ForPlayers(map, [&](Player* player)
        {
            fight.highest = std::max(fight.highest, player->GetLevel());
            if (!player->IsAlive())
                return;
            anyone |= player->IsInCombat();
            control |= !player->HasUnitState(UNIT_STATE_CONTROLLED);
        });
        if (open && control)
            fight.elapsed += diff;
        fight.quiet = fighting ? 0 : fight.quiet + diff;
        fight.idle = fighting || anyone ? 0 : fight.idle + diff;
        return fight.quiet < BOSS_IS_QUIET && fight.idle < NOBODY_FIGHTS;
    }

    void Finish(Map* map, uint8 level, uint32 final)
    {
        Fight const* fight = FightOf(map, final);
        uint32 players = 0;
        uint8 highest = 0;
        ForPlayers(map, [&](Player* player) { ++players; highest = std::max(highest, player->GetLevel()); });
        Visit const visit = VisitOf(map->GetInstanceId());
        bool const deathless = !visit.died && std::max(visit.highest, highest) <= level && players >= 2 && (map->IsRaid() || players <= 10);
        for (Dungeons::Final const& f : Dungeons::FINALS)
        {
            if (f.creature != final || f.map != map->GetId() || (f.mode >= 0 && f.mode != map->GetSpawnMode()))
                continue;
            if (f.deathless && deathless)
                Credit(map, f.deathless);
            if (f.timed && fight && fight->elapsed <= f.seconds * IN_MILLISECONDS && std::max(fight->highest, highest) <= level)
                Credit(map, f.timed);
        }
    }

    class JournalTofuDungeonsMap : public AllMapScript
    {
    public:
        JournalTofuDungeonsMap() : AllMapScript("JournalTofuDungeonsMap", { ALLMAPHOOK_ON_PLAYER_ENTER_ALL, ALLMAPHOOK_ON_MAP_UPDATE }) { }

        void OnPlayerEnterAll(Map* map, Player* player) override
        {
            if (map->IsDungeon() && !player->IsGameMaster() && Dungeons::HasFinal(map->GetId()))
                Note(map->GetInstanceId(), player->GetLevel(), false);
        }

        void OnMapUpdate(Map* map, uint32 diff) override
        {
            if (!map->IsDungeon())
                return;
            if (Fights* fights = map->CustomData.Get<Fights>(FIGHTS))
                std::erase_if(fights->list, [map, diff](Fight& f) { return !Tick(map, f, diff); });
        }
    };

    class JournalTofuDungeonsGuard : public AchievementScript
    {
    public:
        JournalTofuDungeonsGuard() : AchievementScript("JournalTofuDungeonsGuard", { ACHIEVEMENTHOOK_CAN_CHECK_CRITERIA }) { }

        // Map threads, for every criterion the core looks at: the ID first.
        bool CanCheckCriteria(AchievementMgr* mgr, AchievementCriteriaEntry const* criteria) override
        {
            uint32 const achievement = criteria->referredAchievement;
            if (!Dungeons::Is(achievement))
                return true;
            Player* player = mgr->GetPlayer();
            if (!player || !Account::Tracked(player))
                return false;
            if (Dungeons::IsNormalSweep(achievement) || Dungeons::IsHeroicSweep(achievement))
                return player->FindMap() && player->FindMap()->IsHeroic() == Dungeons::IsHeroicSweep(achievement);
            return true;
        }
    };

    class JournalTofuDungeonsCredit : public GlobalScript
    {
    public:
        JournalTofuDungeonsCredit() : GlobalScript("JournalTofuDungeonsCredit", { GLOBALHOOK_ON_AFTER_UPDATE_ENCOUNTER_STATE, GLOBALHOOK_ON_INSTANCEID_REMOVED }) { }

        // The ID is free for another instance.
        void OnInstanceIdRemoved(uint32 instance) override
        {
            {
                std::lock_guard<std::mutex> guard(sVisitLock);
                if (!sVisits.erase(instance))
                    return;
            }
            CharacterDatabase.Execute("DELETE FROM `mod_forever_journal_tofu_dungeon_visit` WHERE `instance` = {}", instance);
        }

        void OnAfterUpdateEncounterState(Map* map, EncounterCreditType type, uint32 creditEntry, Unit* source, Difficulty /*difficulty_fixed*/, DungeonEncounterList const* /*encounters*/, uint32 /*dungeonCompleted*/, bool /*updated*/) override
        {
            if (!map)
                return;
            if (type == ENCOUNTER_CREDIT_CAST_SPELL)
            {
                for (Dungeons::Beaten const& b : Dungeons::BEATEN)
                    if (b.spell == creditEntry && (b.level || source))
                        Finish(map, b.level ? b.level : source->GetLevel(), b.final);
                return;
            }
            if (type != ENCOUNTER_CREDIT_KILL_CREATURE)
                return;
            for (Dungeons::Encounter const& e : Dungeons::SCRIPTED)
                if (e.creature == creditEntry && e.map == map->GetId())
                    Credit(map, e.criterion);
        }
    };

    class JournalTofuDungeonsUnit : public UnitScript
    {
    public:
        JournalTofuDungeonsUnit() : UnitScript("JournalTofuDungeonsUnit", true, { UNITHOOK_ON_UNIT_ENTER_COMBAT, UNITHOOK_ON_UNIT_DEATH }) { }

        void OnUnitEnterCombat(Unit* unit, Unit* /*victim*/) override
        {
            Map* map = unit->FindMap();
            if (!map || !map->IsDungeon() || !unit->IsCreature() || !Dungeons::HasFinal(map->GetId()))
                return;
            uint32 const final = Dungeons::FinalOf(unit->GetEntry());
            if (!final)
                return;
            Fight* fight = FightOf(map, final);
            if (!fight)
            {
                fight = &map->CustomData.GetDefault<Fights>(FIGHTS)->list.emplace_back();
                fight->final = final;
            }
            if (std::find(fight->creatures.begin(), fight->creatures.end(), unit->GetGUID()) == fight->creatures.end())
                fight->creatures.push_back(unit->GetGUID());
        }

        void OnUnitDeath(Unit* unit, Unit* killer) override
        {
            Map* map = unit->FindMap();
            if (!map || !map->IsDungeon() || !Dungeons::HasFinal(map->GetId()))
                return;
            if (Player* player = unit->ToPlayer())
            {
                if (!player->IsGameMaster() && !IsForced(unit, killer))
                    Note(map->GetInstanceId(), player->GetLevel(), true);
                return;
            }
            Creature* creature = unit->ToCreature();
            if (!creature)
                return;
            uint32 const entry = creature->GetEntry();
            for (Dungeons::Encounter const& e : Dungeons::EITHER)
                if (e.creature == entry && e.map == map->GetId())
                    Credit(map, e.criterion);
            uint32 const final = Dungeons::FinalOf(entry);
            if (!final)
                return;
            // Hellfire Ramparts ends with two, in either order.
            if (final == Dungeons::NAZAN)
            {
                Fight* fight = FightOf(map, final);
                if (!fight)
                    return;
                fight->dead.push_back(entry);
                auto isDead = [fight](uint32 one) { return std::find(fight->dead.begin(), fight->dead.end(), one) != fight->dead.end(); };
                if (!isDead(Dungeons::NAZAN) || !isDead(Dungeons::VAZRUDEN))
                    return;
            }
            else if (entry != final)
                return;
            Finish(map, creature->GetLevel(), final);
        }
    };

    class JournalTofuDungeonsWorld : public WorldScript
    {
    public:
        JournalTofuDungeonsWorld() : WorldScript("JournalTofuDungeonsWorld", { WORLDHOOK_ON_STARTUP }) { }

        // The criteria are rows of the internal repo: one that moved would count nothing, and no one would see it.
        void OnStartup() override
        {
            auto check = [](uint32 criterion, uint32 creature)
            {
                AchievementCriteriaEntry const* c = criterion ? sAchievementCriteriaStore.LookupEntry(criterion) : nullptr;
                if (criterion && (!c || !Dungeons::Is(c->referredAchievement) || c->requiredType != ACHIEVEMENT_CRITERIA_TYPE_KILL_CREATURE || c->kill_creature.creatureID != Goals::MadeUpAsset(criterion)))
                    LOG_ERROR("module", "mod-forever-journal: achievement criterion {} (creature {}) is not the dungeon achievements' (sql/db_world/tofu_2026_12_24_01_achievement_overhaul.sql): that encounter counts for nothing", criterion, creature);
            };
            for (Dungeons::Encounter const& e : Dungeons::SCRIPTED)
                check(e.criterion, e.creature);
            for (Dungeons::Encounter const& e : Dungeons::EITHER)
                check(e.criterion, e.creature);
            for (Dungeons::Final const& f : Dungeons::FINALS)
            {
                check(f.deathless, f.creature);
                check(f.timed, f.creature);
            }

            // Visits of instances that still exist.
            CharacterDatabase.DirectExecute("DELETE v FROM `mod_forever_journal_tofu_dungeon_visit` v LEFT JOIN `instance` i ON i.`id` = v.`instance` WHERE i.`id` IS NULL");
            std::lock_guard<std::mutex> guard(sVisitLock);
            sVisits.clear();
            if (QueryResult result = CharacterDatabase.Query("SELECT `instance`, `highest`, `died` FROM `mod_forever_journal_tofu_dungeon_visit`"))
            {
                do
                {
                    Field* f = result->Fetch();
                    sVisits[f[0].Get<uint32>()] = { f[1].Get<uint8>(), f[2].Get<bool>() };
                } while (result->NextRow());
            }
        }
    };
}

void AddJournalTofuDungeons()
{
    new JournalTofuDungeonsGuard();
    new JournalTofuDungeonsCredit();
    new JournalTofuDungeonsMap();
    new JournalTofuDungeonsUnit();
    new JournalTofuDungeonsWorld();
    AddJournalTofuWorldBossGoals(); // in the same block of IDs
}
