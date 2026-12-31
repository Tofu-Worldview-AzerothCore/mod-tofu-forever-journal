/*
 * mod-forever-journal, Tofu Worldview fork: small helpers that more than one page's code needs. A helper that a second file wants moves here; it is never copied. JournalAccount.h has whose progress counts (Account::Tracked).
 *
 * Released under the MIT License.
 */

#ifndef MOD_FOREVER_JOURNAL_SHARED_H
#define MOD_FOREVER_JOURNAL_SHARED_H

#include "DatabaseEnvFwd.h"
#include "Define.h"
#include "SharedDefines.h"
#include <cstddef>
#include <initializer_list>
#include <mutex>
#include <string>
#include <unordered_map>
#include <unordered_set>
#include <utility>
#include <vector>

class Player;
struct AreaTableEntry;

namespace Journal::Shared
{
    // Whether no person plays this character now: any bot, an altbot included. Account::Tracked is the other question, whose progress counts, and it counts altbots.
    bool PlayedByBot(Player* player);

    // The zone an area is in (an area of a subzone, a subzone of a zone), and its ID, 0 without one.
    AreaTableEntry const* TopArea(uint32 areaId);
    uint32 TopZone(uint32 areaId);

    // The four continents.
    constexpr bool IsOpenMap(uint32 map) { return map == 0 || map == 1 || map == 530 || map == 571; }
    // And the Scarlet Enclave, a map of its own that is a part of the Eastern Kingdoms.
    constexpr bool IsOpenMapOrEnclave(uint32 map) { return IsOpenMap(map) || map == 609; }

    // The zone of a place on an open map in the normal phase, 0 in an instance. Startup only: it reads the map files, and keeps the freeze detector quiet meanwhile.
    uint32 ZoneAt(uint32 map, float x, float y, float z, uint32* areaOut = nullptr);

    // The stages a spawn is there for when it stands in nothing but the phases of the eras (mod-individual-progression's IndividualProgressionEras.cpp): from the first until the second, 255 for good. { 0, 255 } for any other phase, and while era locks are off.
    std::pair<uint8, uint8> ErasOfPhases(uint32 phaseMask);

    // A spot in percent of its zone's map, which it may lie off; false for a zone without a map.
    bool ZonePercent(uint32 zone, float x, float y, float& zx, float& zy);

    // Where a kind of creature stands in a zone, for the ground J.OpenGround (CoreOpeningList.lua) circles on Exploration: x_y_x_y rows in tenths of a percent, spots closer than 1.2% taken together. Nothing for a zone without a map.
    std::vector<std::string> GroundRows(uint32 zone, std::vector<std::pair<float, float>> const& spots);

    // The average item level of what a character wears, without shirt and tabard; 0 for nothing. WornItemLevel: of one in the world. The rest by their saved items: WornItemsQuery is the query for these characters, and WornItemLevels reads its answer, by character.
    uint32 WornItemLevel(Player* player);
    std::string WornItemsQuery(std::vector<uint32> const& characters);
    std::unordered_map<uint32, uint32> WornItemLevels(QueryResult result);

    // Whether a name, in any case, has one of these in it or at its start, or is empty: how the database marks what nobody is meant to see. Each list has its own marks.
    bool IsMarked(std::string const& name, std::initializer_list<char const*> anywhere, std::initializer_list<char const*> atStart);

    // A text, escaped, cut to fit `limit` bytes once escaped (escaping can triple a character): never inside a %XX or a UTF-8 character.
    std::string Fit(std::string const& text, std::size_t limit);

    // Adds the quests a spell or a SmartAI script offers. Startup only.
    void AddOfferedQuests(std::unordered_set<uint32>& quests);

    // A side's letter in a message to the addon; neutral: the one for neither side.
    constexpr char TeamLetter(TeamId team, char neutral = 'A') { return team == TEAM_HORDE ? 'H' : team == TEAM_ALLIANCE ? 'A' : neutral; }

    // Whether an achievement and its criterion are in the DBC tables as the code expects them: of this type, with this asset, and with a script row when it is a made-up one. If not, it is added to `wrong`, for the log.
    void NeedCriterion(std::string& wrong, uint32 criterion, uint32 achievement, uint32 type, uint32 asset);
    void NeedMadeUpCriterion(std::string& wrong, uint32 criterion, uint32 achievement);

    // Runs check(player) for the online players of these characters that are in the world.
    void ForPlayersInWorld(std::vector<uint32> const& characters, void (*check)(Player*));

    // The same for every session (by character) that is ready. World thread, not with the lock held.
    template <typename Sessions>
    void CheckReady(std::mutex& lock, Sessions const& sessions, void (*check)(Player*))
    {
        std::vector<uint32> ready;
        {
            std::lock_guard<std::mutex> guard(lock);
            for (auto const& [character, session] : sessions)
                if (session.ready)
                    ready.push_back(character);
        }
        ForPlayersInWorld(ready, check);
    }

    // Due(diff) is true once every `period` milliseconds while the Journal is on.
    class Timer
    {
    public:
        explicit Timer(uint32 period) : _period(period) { }
        bool Due(uint32 diff);

    private:
        uint32 _period;
        uint32 _elapsed = 0;
    };
}

#endif
