/*
 * mod-forever-journal, Tofu Worldview fork: Making the Impossible Possible (60299, the full run) on many characters of an account (Chris, 2026-12-26). IDs: JournalTofuGoals.h.
 *
 *   60590  a full run with every class, whatever the faction
 *   60591  with every class of the Alliance; 60592 with every class of the Horde
 *   60593  with every class of both factions
 *
 * Counted over the account's characters as they are now, when a character finishes a full run and at every login of one that has. A character stands for its own class and the faction it is in, so 60593 needs twenty characters that hold 60299 at the same time. It does not go by 60591 and 60592: ten characters could earn one, change faction, and earn the other.
 *
 * Each is granted once per account, to the character whose check finds the set complete. Every character with a full run has a part in it. The criteria, one for each class (and faction), are kill criteria on made-up creatures, raised here so that the windows show which classes are done. They never complete the achievement (IsCompletedCriteria), because a saved count outlives a deleted or changed character.
 *
 * Sync never copies these (Goals::IsChallenge). Altbots count and can be the one that gets an achievement; random and addclass bots never do. The guard and the pets in the letters are JournalTofuGoals.cpp's, as for all of the server's own achievements.
 *
 * Released under the MIT License.
 */

#include "JournalTofuGoals.h"

#include "AchievementMgr.h"
#include "AchievementScript.h"
#include "DBCStores.h"
#include "Journal.h"
#include "JournalAccount.h"
#include "Log.h"
#include "Player.h"
#include "PlayerScript.h"
#include "WorldScript.h"
#include <array>
#include <string>

namespace
{
    using namespace Journal;
    using namespace Journal::Goals;

    constexpr Milliseconds LOGIN_DELAY = 5s;   // after JournalTofuGoals.cpp's login check
    constexpr std::array<TeamId, 2> TEAMS = { TEAM_ALLIANCE, TEAM_HORDE };

    // Which classes have a full run, by team and by slot of CLASSES.
    using Runs = std::array<std::array<bool, CLASS_SLOTS>, 2>;

    Runs RunsOf(Account::Snapshot const& snap)
    {
        Runs runs{};
        if (std::vector<Account::Done> const* who = snap.Who(Account::KIND_ACHIEVEMENT, FULL_RUN))
            for (Account::Done const& done : *who)
                for (Account::Character const& c : snap.characters)
                    if (c.guid == done.guid && c.team < runs.size())
                        if (uint8 const slot = SlotOf(c.cls); slot < CLASS_SLOTS)
                            runs[c.team][slot] = true;
        return runs;
    }

    bool Complete(Runs const& runs, uint32 achievement)
    {
        for (uint8 slot = 0; slot < CLASS_SLOTS; ++slot)
        {
            bool const alliance = runs[TEAM_ALLIANCE][slot];
            bool const horde = runs[TEAM_HORDE][slot];
            bool const done = achievement == FULL_RUNS_ANY ? alliance || horde : achievement == FULL_RUNS_ALLIANCE ? alliance : achievement == FULL_RUNS_HORDE ? horde : alliance && horde;
            if (!done)
                return false;
        }
        return true;
    }

    void Check(Player* player)
    {
        if (!player->HasAchieved(FULL_RUN))
            return;
        Account::Load(player, { { Account::KIND_ACHIEVEMENT, { FULL_RUN, FULL_RUNS_ANY, FULL_RUNS_ALLIANCE, FULL_RUNS_HORDE, FULL_RUNS_BOTH } } }, [](Player* viewer, Account::Snapshot const& snap)
        {
            // In GM mode the core gives no achievement, and says so for each.
            if (!viewer || viewer->IsGameMaster() || !viewer->HasAchieved(FULL_RUN))
                return;
            Runs const runs = RunsOf(snap);
            for (uint32 id = FULL_RUNS_ANY; id <= FULL_RUNS_BOTH; ++id)
            {
                if ((id == FULL_RUNS_ALLIANCE || id == FULL_RUNS_HORDE) && viewer->GetTeamId(true) != (id == FULL_RUNS_HORDE ? TEAM_HORDE : TEAM_ALLIANCE))
                    continue;
                AchievementEntry const* ach = sAchievementStore.LookupEntry(id);
                if (!ach || viewer->HasAchieved(id))
                    continue;
                for (TeamId team : TEAMS)
                    for (uint8 slot = 0; slot < CLASS_SLOTS; ++slot)
                        if (runs[team][slot])
                            if (uint32 const criterion = FullRunsCriterion(id, CLASSES[slot], team))
                                RaiseTo(viewer, criterion, 1);
                if (!Complete(runs, id) || snap.Has(Account::KIND_ACHIEVEMENT, id))
                    continue;
                viewer->CompletedAchievement(ach);
                LOG_INFO("module", "mod-forever-journal: {} finished achievement {} with the full runs of its account", viewer->GetName(), id);
            }
        });
    }

    class JournalTofuFullRunsPlayer : public PlayerScript
    {
    public:
        JournalTofuFullRunsPlayer() : PlayerScript("JournalTofuFullRunsPlayer", { PLAYERHOOK_ON_LOGIN, PLAYERHOOK_ON_ACHI_COMPLETE }) { }

        void OnPlayerLogin(Player* player) override
        {
            if (GetConfig().enabled && Account::Tracked(player))
                player->m_Events.AddEventAtOffset([player] { Check(player); }, LOGIN_DELAY);
        }

        // The character already has it here.
        void OnPlayerAchievementComplete(Player* player, AchievementEntry const* ach) override
        {
            if (ach->ID == FULL_RUN && GetConfig().enabled && Account::Tracked(player))
                Check(player);
        }
    };

    class JournalTofuFullRunsGuard : public AchievementScript
    {
    public:
        JournalTofuFullRunsGuard() : AchievementScript("JournalTofuFullRunsGuard", { ACHIEVEMENTHOOK_IS_COMPLETED_CRITERIA }) { }

        // Map threads, for every criterion the core looks at.
        bool IsCompletedCriteria(AchievementMgr* /*mgr*/, AchievementCriteriaEntry const* /*criteria*/, AchievementEntry const* achievement, CriteriaProgress const* /*progress*/) override
        {
            return !IsFullRuns(achievement->ID);
        }
    };

    class JournalTofuFullRunsWorld : public WorldScript
    {
    public:
        JournalTofuFullRunsWorld() : WorldScript("JournalTofuFullRunsWorld", { WORLDHOOK_ON_STARTUP }) { }

        void OnStartup() override
        {
            std::string wrong;
            for (uint32 id = FULL_RUNS_ANY; id <= FULL_RUNS_BOTH; ++id)
            {
                if (!sAchievementStore.LookupEntry(id))
                    wrong += " achievement " + std::to_string(id);
                for (TeamId team : TEAMS)
                    for (uint8 classId : CLASSES)
                        if (uint32 const criterion = FullRunsCriterion(id, classId, team))
                        {
                            AchievementCriteriaEntry const* c = sAchievementCriteriaStore.LookupEntry(criterion);
                            if (!c || c->referredAchievement != id || c->kill_creature.creatureID != MadeUpAsset(criterion))
                                wrong += " criterion " + std::to_string(criterion);
                        }
            }
            if (!wrong.empty())
                LOG_ERROR("module", "mod-forever-journal: the achievements for full runs on many characters are missing or wrong in the server's data (the internal repo's tofu_2026_12_24_01):{}", wrong);
        }
    };
}

void AddJournalTofuFullRuns()
{
    new JournalTofuFullRunsPlayer();
    new JournalTofuFullRunsGuard();
    new JournalTofuFullRunsWorld();
}
