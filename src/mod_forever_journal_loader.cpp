/*
 * mod-forever-journal loader.
 *
 * AzerothCore looks up a loader symbol derived from the module's folder name: for folder
 * "mod-forever-journal" that symbol is exactly "Addmod_forever_journalScripts".
 * If you clone the repo under a different folder name, rename this function to match.
 *
 * Released under the MIT License.
 */

#include "JournalTofu.h"
#include "JournalTofuCounts.h"
#include "JournalTofuGoals.h"
#include "JournalTofuPaths.h"
#include "JournalTofuGoalsProfessions.h"
#include "JournalTofuGoalsQuests.h"
#include "JournalTofuInstance.h"
#include "JournalTofuIsland.h"
#include "JournalTofuPvpRank.h"
#include "JournalTofuServiceGoals.h"
#include "JournalTofuTargets.h"
#include "JournalTofuVendorGoods.h"
#include "JournalTofuWarEffort.h"
#include "JournalTofuWorld.h"

void AddJournalScripts();

void Addmod_forever_journalScripts()
{
    AddJournalScripts();
    // Tofu: the account-wide progress reads first, so they exist when the tabs register.
    AddJournalTofuAccount();
    AddJournalTofuSync();
    // Tofu: one per Tofu tab (JournalTofu.h).
    AddJournalTofuAchievements();
    AddJournalTofuStatistics();
    AddJournalTofuChallenges();
    AddJournalTofuGear();
    // Tofu: the Stable. After AddJournalScripts, whose startup builds the index and the eras, and whose talk hook (lore) runs before this one takes a stable master's menu.
    AddJournalTofuCollectStable();
    AddJournalTofuProfessions();
    // Tofu: World's Exploration map, Library, and Rares, Critters, and World Bosses. After AddJournalScripts, whose startup builds the index, the sources, and the quests.
    AddJournalTofuExplore();
    AddJournalTofuQuests();
    AddJournalTofuQuestPlaces();
    AddJournalTofuTargets();
    AddJournalTofuLibrary();
    AddJournalTofuBounty();
    AddJournalTofuPvp();
    // Tofu: the vanilla PvP rank award (PvP silo V7, JournalTofuPvpRank.h).
    AddJournalTofuPvpRank();
    // Tofu: the rules, counters, and grants of the server's own achievements (JournalTofuGoals.h).
    AddJournalTofuGoals();
    // Tofu: the PvP achievements a faction's characters work on together (JournalTofuWarEffort.h).
    AddJournalTofuWarEffort();
    // Tofu: Making the Impossible Possible on many characters of an account (JournalTofuFullRuns.cpp).
    AddJournalTofuFullRuns();
    // Tofu: Path of the <class>, a level, a raid, and an arena deed in different specializations, and all ten of them on one account (JournalTofuPaths.cpp).
    AddJournalTofuPaths();
    // Tofu: GM Island, Gizzlo, Asmongold, and the profession tomes and specializations (JournalTofuIsland.h).
    AddJournalTofuIsland();
    // Tofu: characters, Character Services, Character Stats, the Hearthstone, and the first challenge (JournalTofuServiceGoals.h).
    AddJournalTofuServiceGoals();
    // Tofu: every quest of a zone, over the account (JournalTofuGoalsQuests.h). After AddJournalScripts, whose startup builds the quest index.
    AddJournalTofuGoalsQuests();
    // Tofu: the profession achievements (JournalTofuGoalsProfessions.h). After AddJournalTofuProfessions, whose startup lists the recipes.
    AddJournalTofuGoalsProfessions();
    AddJournalTofuRedirect();
    AddJournalTofuServer();
    AddJournalTofuPatches();
    AddJournalTofuStats();
    AddJournalTofuCollections();
    // Tofu: bosses defeated and who has what (JournalTofuCounts.h). After AddJournalScripts, whose startup builds the index.
    AddJournalTofuCounts();
    // Tofu: where the player is, for the instance maps.
    AddJournalTofuInstanceMap();
    // Tofu: the numbers of a fight and what the group makes of them.
    AddJournalTofuInstance();
    // Tofu: what vendors sell, for every page that lists goods, Badges and Emblems, Reputations, and World Events. After AddJournalScripts, whose startup builds the index and the quests.
    AddJournalTofuVendorGoods();
    AddJournalTofuEmblems();
    AddJournalTofuReputations();
    AddJournalTofuWorldEvents();
    AddJournalTofuPeople();
    AddJournalTofuGroup();
    // Tofu: Fish caught counts only fish.
    AddJournalTofuFishing();
}
