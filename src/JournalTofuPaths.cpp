/*
 * mod-forever-journal, Tofu Worldview fork: Path of the <class> (Chris, 2026-12-27), 9320 to 9328 and 60594, and 60595 for all ten. IDs and arithmetic: JournalTofuPaths.h.
 *
 * A Path asks one character to master its class: reach level 80, defeat the Lich King (any size and difficulty), and win a rated arena match that leaves it with a personal rating of ARENA_RATING, each in a different specialization. The player picks which specialization does what. Druids have four, so theirs asks for the Lich King twice.
 *   The specialization is the talent tree with the most points of the active talents, at the moment of the deed. A change right before it is allowed. Feral with a point in Protector of the Pack is a bear, without one a cat: a form can be put on for a second, and the Lich King's last blow takes everyone out of it.
 *   Every specialization a deed is done in is kept, so a deed done twice can free one for another deed (Counted).
 *   A character that was level 80 before the rule, or had no talents when it got there, has the specialization of its next login.
 *
 * Kept in the player setting SETTING: DONE, then the specializations of each deed as bits. The criteria are kill criteria on made-up creatures (JournalTofuGoals.h), raised for the deeds that count. Until 2026-12-27 a Path asked for level 80 within 100 hours; at each start the ones without DONE are taken back (their mounts stay), because all ten bring a title.
 *
 * 60595: every character of an account that holds all ten between its characters gets it, at its next login or when the last one completes. Its criteria show which classes are done and never complete it, because a saved count outlives a deleted character.
 *
 * Altbots count; random and addclass bots never do.
 *
 * Released under the MIT License.
 */

#include "JournalTofuPaths.h"

#include "AchievementMgr.h"
#include "AchievementScript.h"
#include "AllBattlegroundScript.h"
#include "ArenaTeam.h"
#include "Battleground.h"
#include "Chat.h"
#include "Creature.h"
#include "DBCStores.h"
#include "DatabaseEnv.h"
#include "Journal.h"
#include "JournalAccount.h"
#include "JournalTofuGoals.h"
#include "Log.h"
#include "Map.h"
#include "Player.h"
#include "PlayerScript.h"
#include "PlayerSettings.h"
#include "StringFormat.h"
#include "UnitScript.h"
#include "World.h"
#include "WorldScript.h"
#include "WorldSession.h"
#include <vector>

namespace
{
    using namespace Journal;
    using namespace Journal::Paths;

    constexpr char const* SETTING = "mod-forever-journal-path";
    constexpr uint32 DONE = 0;                  // 1: completed by this rule
    constexpr uint32 FIRST_DEED = 1;            // + a Deed: DEED_LICH_KING_AGAIN has none of its own, it shares DEED_LICH_KING's
    constexpr Milliseconds LOGIN_DELAY = 5s;    // after the core's and mod-retail-achievements' login checks
    constexpr uint32 PROTECTOR_OF_THE_PACK[] = { 57873, 57876, 57877 };

    constexpr char const* SPECS[CLASS_COUNT][4] =
    {
        { "Arms", "Fury", "Protection", "" },
        { "Holy", "Protection", "Retribution", "" },
        { "Beast Mastery", "Marksmanship", "Survival", "" },
        { "Assassination", "Combat", "Subtlety", "" },
        { "Discipline", "Holy", "Shadow", "" },
        { "Blood", "Frost", "Unholy", "" },
        { "Elemental", "Enhancement", "Restoration", "" },
        { "Arcane", "Fire", "Frost", "" },
        { "Affliction", "Demonology", "Destruction", "" },
        { "Balance", "Feral (Cat)", "Feral (Bear)", "Restoration" },
    };

    char const* SpecName(uint8 classId, uint8 spec)
    {
        for (uint8 i = 0; i < CLASS_COUNT; ++i)
            if (CLASSES[i] == classId && spec < 4)
                return SPECS[i][spec];
        return "";
    }

    uint8 SpecOf(Player* player)
    {
        uint8 points[3] = { 0, 0, 0 };
        player->GetTalentTreePoints(points);
        uint8 tree = 0;
        for (uint8 i = 1; i < 3; ++i)
            if (points[i] > points[tree])
                tree = i;
        if (!points[tree])
            return NO_SPEC;
        if (player->getClass() != CLASS_DRUID)
            return tree;
        if (tree == 1)
        {
            for (uint32 spell : PROTECTOR_OF_THE_PACK)
                if (player->HasTalent(spell, player->GetActiveSpec()))
                    return SPEC_BEAR;
            return SPEC_CAT;
        }
        return tree == 2 ? SPEC_RESTORATION : tree;
    }

    // setting: the value of SETTING at an index.
    template <typename Setting>
    Masks MasksFrom(uint8 classId, Setting setting)
    {
        Masks masks{};
        for (uint8 deed : { DEED_LEVEL, DEED_LICH_KING, DEED_ARENA })
            masks[deed] = uint8(setting(FIRST_DEED + deed));
        if (DeedsOf(classId) > DEED_LICH_KING_AGAIN)
            masks[DEED_LICH_KING_AGAIN] = masks[DEED_LICH_KING];
        return masks;
    }

    Masks MasksOf(Player* player)
    {
        return MasksFrom(player->getClass(), [player](uint32 index) { return player->GetPlayerSetting(SETTING, index).value; });
    }

    // Raises the criteria of the deeds that count. How many do.
    uint8 Raise(Player* player)
    {
        uint8 const classId = player->getClass();
        AchievementMgr* mgr = player->GetAchievementMgr();
        std::array<bool, MAX_DEEDS> before{};
        for (uint8 deed = 0; deed < DeedsOf(classId); ++deed)
            if (AchievementCriteriaEntry const* c = sAchievementCriteriaStore.LookupEntry(Criterion(classId, deed)))
                if (CriteriaProgress const* progress = mgr->GetCriteriaProgress(c))
                    before[deed] = progress->counter > 0;
        std::array<bool, MAX_DEEDS> const counted = Counted(MasksOf(player), before);
        uint8 count = 0;
        for (uint8 deed = 0; deed < DeedsOf(classId); ++deed)
            if (counted[deed])
            {
                ++count;
                Goals::RaiseTo(player, Criterion(classId, deed), 1);
            }
        return count;
    }

    bool MayWork(Player* player)
    {
        uint32 const path = Of(player->getClass());
        return path && GetConfig().enabled && Account::Tracked(player) && !player->IsGameMaster() && !player->HasAchieved(path) && sAchievementStore.LookupEntry(path);
    }

    void Note(Player* player, Deed deed)
    {
        if (!MayWork(player))
            return;
        uint8 const spec = SpecOf(player);
        if (spec == NO_SPEC)
            return;
        uint32 const mask = player->GetPlayerSetting(SETTING, FIRST_DEED + deed).value;
        if (mask & (1u << spec))
            return;
        player->UpdatePlayerSetting(SETTING, FIRST_DEED + deed, mask | (1u << spec));
        uint32 const path = Of(player->getClass());
        uint8 const count = Raise(player);
        char const* what = deed == DEED_LEVEL ? "level 80" : deed == DEED_ARENA ? "the rated arena win" : "the Lich King";
        LOG_INFO("module", "mod-forever-journal: {} did {} as {} for achievement {} ({} of {})", player->GetName(), what, SpecName(player->getClass(), spec), path, count, DeedsOf(player->getClass()));
        ChatHandler(player->GetSession()).PSendSysMessage("{}: {} is recorded as {}. {} of {} done.", sAchievementStore.LookupEntry(path)->name[LOCALE_enUS], what, SpecName(player->getClass(), spec), count, DeedsOf(player->getClass()));
    }

    void NoteLevel(Player* player)
    {
        if (player->GetLevel() >= LEVEL && MayWork(player) && !player->GetPlayerSetting(SETTING, FIRST_DEED + DEED_LEVEL).value)
            Note(player, DEED_LEVEL);
    }

    // The achievement for all ten.
    void CheckAll(Player* player)
    {
        if (player->HasAchieved(ALL))
            return;
        std::vector<uint32> wanted = { ALL };
        for (uint8 classId : CLASSES)
            wanted.push_back(Of(classId));
        Account::Load(player, { { Account::KIND_ACHIEVEMENT, wanted } }, [](Player* viewer, Account::Snapshot const& snap)
        {
            // In GM mode the core gives no achievement, and says so for each.
            AchievementEntry const* ach = sAchievementStore.LookupEntry(ALL);
            if (!viewer || !ach || viewer->IsGameMaster() || viewer->HasAchieved(ALL))
                return;
            uint8 held = 0;
            for (uint8 classId : CLASSES)
                if (snap.Has(Account::KIND_ACHIEVEMENT, Of(classId)))
                {
                    ++held;
                    Goals::RaiseTo(viewer, AllCriterion(classId), 1);
                }
            // Once the account has it, a deleted character takes it from nobody.
            if (held < CLASS_COUNT && !snap.Has(Account::KIND_ACHIEVEMENT, ALL))
                return;
            viewer->CompletedAchievement(ach);
            LOG_INFO("module", "mod-forever-journal: {} has achievement {}: its account finished every class's Path", viewer->GetName(), ALL);
        });
    }

    class JournalTofuPathsPlayer : public PlayerScript
    {
    public:
        JournalTofuPathsPlayer() : PlayerScript("JournalTofuPathsPlayer", { PLAYERHOOK_ON_LOGIN, PLAYERHOOK_ON_LEVEL_CHANGED, PLAYERHOOK_ON_ACHI_COMPLETE }) { }

        void OnPlayerLogin(Player* player) override
        {
            if (!GetConfig().enabled || !Account::Tracked(player))
                return;
            player->m_Events.AddEventAtOffset([player]
            {
                NoteLevel(player);
                if (MayWork(player))
                    Raise(player);      // what GM mode refused at the time
                CheckAll(player);
            }, LOGIN_DELAY);
        }

        void OnPlayerLevelChanged(Player* player, uint8 /*oldLevel*/) override
        {
            if (player->IsInWorld())
                NoteLevel(player);
        }

        // The character already has it here. Saved with the achievement, so the start's check never finds one without the other.
        void OnPlayerAchievementComplete(Player* player, AchievementEntry const* ach) override
        {
            if (!Is(ach->ID))
                return;
            player->UpdatePlayerSetting(SETTING, DONE, 1);
            if (GetConfig().enabled && Account::Tracked(player))
                CheckAll(player);
        }
    };

    class JournalTofuPathsUnit : public UnitScript
    {
    public:
        JournalTofuPathsUnit() : UnitScript("JournalTofuPathsUnit", true, { UNITHOOK_ON_UNIT_DEATH }) { }

        // Map threads. Everyone in the raid, as for the kill's own achievements.
        void OnUnitDeath(Unit* unit, Unit* /*killer*/) override
        {
            if (unit->GetEntry() != LICH_KING || !unit->IsCreature() || unit->GetMapId() != LICH_KING_MAP)
                return;
            if (Map* map = unit->FindMap())
                map->DoForAllPlayers([](Player* player)
                {
                    NoteLevel(player);
                    Note(player, DEED_LICH_KING);
                });
        }
    };

    class JournalTofuPathsArena : public AllBattlegroundScript
    {
    public:
        JournalTofuPathsArena() : AllBattlegroundScript("JournalTofuPathsArena", { ALLBATTLEGROUNDHOOK_ON_BATTLEGROUND_END_REWARD }) { }

        // Once for each player still in the arena when it ends, after the ratings changed (Arena::EndBattleground).
        void OnBattlegroundEndReward(Battleground* bg, Player* player, TeamId winnerTeamId) override
        {
            if (!bg->isArena() || !bg->isRated() || player->GetBgTeamId() != winnerTeamId || player->GetArenaPersonalRating(ArenaTeam::GetSlotByType(bg->GetArenaType())) < ARENA_RATING)
                return;
            NoteLevel(player);
            Note(player, DEED_ARENA);
        }
    };

    class JournalTofuPathsGuard : public AchievementScript
    {
    public:
        JournalTofuPathsGuard() : AchievementScript("JournalTofuPathsGuard", { ACHIEVEMENTHOOK_IS_COMPLETED_CRITERIA }) { }

        // Map threads, for every criterion the core looks at.
        bool IsCompletedCriteria(AchievementMgr* /*mgr*/, AchievementCriteriaEntry const* /*criteria*/, AchievementEntry const* achievement, CriteriaProgress const* /*progress*/) override
        {
            return achievement->ID != ALL;
        }
    };

    class JournalTofuPathsWorld : public WorldScript
    {
    public:
        JournalTofuPathsWorld() : WorldScript("JournalTofuPathsWorld", { WORLDHOOK_ON_STARTUP }) { }

        void OnStartup() override
        {
            std::string wrong;
            auto check = [&wrong](uint32 achievement, uint32 criterion)
            {
                AchievementCriteriaEntry const* c = sAchievementCriteriaStore.LookupEntry(criterion);
                if (!sAchievementStore.LookupEntry(achievement) || !c || c->referredAchievement != achievement || c->kill_creature.creatureID != Goals::MadeUpAsset(criterion))
                    wrong += " " + std::to_string(achievement) + "/" + std::to_string(criterion);
            };
            for (uint8 classId : CLASSES)
            {
                for (uint8 deed = 0; deed < DeedsOf(classId); ++deed)
                    check(Of(classId), Criterion(classId, deed));
                check(ALL, AllCriterion(classId));
            }
            if (!wrong.empty())
            {
                LOG_ERROR("module", "mod-forever-journal: Path of the <class> is missing or wrong in the server's data (the internal repo's tofu_2026_12_24_01), achievement/criterion:{}", wrong);
                return;
            }
            // Without player settings no DONE is ever saved, and every one would look like an old one.
            if (!GetConfig().enabled || !sWorld->getBoolConfig(CONFIG_PLAYER_SETTINGS_ENABLED))
                return;
            std::string const old = "a.`achievement` BETWEEN " + std::to_string(FIRST) + " AND " + std::to_string(LAST) + " AND NOT EXISTS (SELECT 1 FROM `character_settings` s WHERE s.`guid` = a.`guid` AND s.`source` = '" + SETTING + "' AND s.`data` LIKE '1 %')";
            QueryResult result = CharacterDatabase.Query("SELECT COUNT(*) FROM `character_achievement` a WHERE " + old);
            if (!result || !result->Fetch()[0].Get<uint64>())
                return;
            LOG_INFO("module", "mod-forever-journal: {} Path of the <class> achievement(s) from before the three deeds taken back", result->Fetch()[0].Get<uint64>());
            CharacterDatabase.DirectExecute("DELETE a FROM `character_achievement` a WHERE " + old);
        }
    };
}

uint32 Journal::Paths::OpenPath(Player* player)
{
    return MayWork(player) ? Of(player->getClass()) : 0;
}

std::string Journal::Paths::SpecNames(uint8 classId, uint8 mask)
{
    std::string names;
    for (uint8 spec = 0; spec < 4; ++spec)
        if (mask & (1 << spec))
            names += (names.empty() ? "" : "+") + std::string(SpecName(classId, spec));
    return names.empty() ? "-" : names;
}

void Journal::Paths::LoadMasks(Player* viewer, std::function<void(Player*, std::unordered_map<uint32, Masks> const&)> callback)
{
    WorldSession* session = viewer->GetSession();
    ObjectGuid const guid = viewer->GetGUID();
    std::string const query = Acore::StringFormat("SELECT CAST(c.`guid` AS UNSIGNED), CAST(c.`class` AS UNSIGNED), s.`data` FROM `character_settings` s JOIN `characters` c ON c.`guid` = s.`guid` WHERE c.`account` = {} AND c.`deleteInfos_Name` IS NULL AND s.`source` = '{}'", session->GetAccountId(), SETTING);
    session->GetQueryProcessor().AddCallback(CharacterDatabase.AsyncQuery(query).WithCallback([session, guid, callback = std::move(callback)](QueryResult result)
    {
        Player* player = session->GetPlayer();
        if (!player || player->GetGUID() != guid)
            return;
        std::unordered_map<uint32, Masks> all;
        if (result)
        {
            do
            {
                Field* f = result->Fetch();
                PlayerSettingVector const saved = PlayerSettingsStore::ParseSettingsData(f[2].Get<std::string>());
                all[uint32(f[0].Get<uint64>())] = MasksFrom(uint8(f[1].Get<uint64>()), [&saved](uint32 index) { return index < saved.size() ? saved[index].value : 0; });
            } while (result->NextRow());
        }
        if (Of(player->getClass()))
            all[guid.GetCounter()] = MasksOf(player);
        callback(player, all);
    }));
}

void AddJournalTofuPaths()
{
    new JournalTofuPathsPlayer();
    new JournalTofuPathsUnit();
    new JournalTofuPathsArena();
    new JournalTofuPathsGuard();
    new JournalTofuPathsWorld();
}
