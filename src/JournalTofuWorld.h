/*
 * mod-forever-journal, Tofu Worldview fork: what the open world tabs share with each other (Quests, the Exploration map, the Library, and Rares, Critters, and World Bosses).
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_WORLD_H
#define MOD_JOURNAL_TOFU_WORLD_H

#include "JournalAccount.h"
#include <functional>
#include <string>
#include <vector>

class Player;
struct GameObjectTemplate;

namespace Journal::Quests
{
    // Someone (or something) that gives quests in a zone: kind C creature, G object. total: the quests of theirs a view lists there, left: those it has not done.
    struct GiverPin
    {
        char kind = 'C';
        uint32 entry = 0;
        std::string name;
        uint32 map = 0;
        float x = 0.0f;
        float y = 0.0f;
        uint32 total = 0;
        uint32 left = 0;
    };

    // The givers standing in a zone, of the quests Quests lists there by zone. The snapshot needs KIND_QUEST for every view but the character's own.
    std::vector<GiverPin> GiversIn(Player* player, Account::View view, Account::Snapshot const& snapshot, uint32 zoneId);

    // The zone a quest is listed under (0: none), and the TeamId that alone can do it (-1: both). False for a quest that is not listed.
    bool PlaceOf(uint32 questId, uint32& zone, int8& team);
    // The progression stage the quest opens at, 0 for one that is there from the start.
    uint8 StageOf(uint32 questId);

    // Who a quest is for, as the last three fields of a row that names it: <side 0 both, 1 Alliance, 2 Horde>,<race mask, 0 whole faction or all>,<class mask, 0 all>. The addon reads them with J.QuestWho. After Quests::Build.
    std::string WhoFields(uint32 questId);

    // Whether Quests lists a quest as one nobody can do. After Quests::Build.
    bool NobodyCanDo(uint32 questId);
}

namespace Journal::Bounty
{
    // The base entry of the boss that World Bosses lists for a creature, 0 for any other creature.
    uint32 WorldBossOf(uint32 entry);
}

namespace Journal::Lore
{
    // The first page a readable object shows (a book, plaque, or gravestone), 0 for any other object.
    uint32 PageOf(GameObjectTemplate const* info);

    // A character read a text, by its first page: recorded the first time, with the banner. For a text it can read without the thing itself (the Library's copies).
    void Read(Player* player, uint32 page);
}

namespace Journal::Explore
{
    // What Sync can bring one character of the land the account knows (Chris, 2026-12-31). A zone comes from the one character that explored the most of it, whatever its side; flight paths come from characters of the same side alone.
    struct Known
    {
        std::vector<uint32> areas;  // to mark as explored, places the maps don't name included
        uint32 places = 0;          // those of them the Exploration page lists
        std::vector<uint32> stops;  // flight paths (TaxiNodes.dbc)
        uint32 heldPlaces = 0;      // past the character's progression stage
        uint32 heldStops = 0;
    };

    // Works it out from the account's characters and calls answer on the player's session, unless the player is gone by then. Other characters are read as of their last save.
    void Load(Player* player, Account::Snapshot const& snapshot, std::function<void(Player*, Known const&)> answer);

    // Marks the areas explored and the flight paths known. The core pays no discovery experience for an area marked like this. Criteria that ask for these areas are met too, so an achievement can complete.
    void Give(Player* player, Known const& known);

    // Whether an achievement asks for explored places, or for nothing but such achievements (Explore Kalimdor, World Explorer).
    bool IsAchievement(uint32 achievement);
}

// Exploration (JournalTofuExplore.cpp) and the Library (JournalTofuLibrary.cpp); the loader calls them.
void AddJournalTofuExplore();
// Quests' sources for the page's right side, command QST (JournalQuests.cpp).
void AddJournalTofuQuests();
// Where a quest is done, for the page's map, command QAR (JournalTofuQuestPlaces.cpp).
void AddJournalTofuQuestPlaces();
void AddJournalTofuLibrary();

#endif
