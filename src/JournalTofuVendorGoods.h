/*
 * mod-forever-journal, Tofu Worldview fork: core's look at vendors: where one stands, from which progression stage a character sees it there, and what vendors sell for a currency, for a faction's standing, or during an event. Every page that lists goods asks here (JournalTofuVendorGoods.cpp has the command VND).
 *
 * World thread only, after startup.
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_VENDOR_GOODS_H
#define MOD_JOURNAL_TOFU_VENDOR_GOODS_H

#include "Define.h"
#include <functional>
#include <map>
#include <optional>
#include <set>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

class Player;
struct ItemExtendedCostEntry;
struct ItemTemplate;

namespace Journal::Vendors
{
    struct Spot
    {
        uint32 entry;
        uint32 map;
        uint32 phaseMask;
        uint32 zone;    // 0 inside an instance
        float x;
        float y;
        uint32 script;  // the spawn's script, else its template's
        int32 event;    // the game event that spawns it, negative when the event takes it away, 0 for none
    };

    // Every spawn of a creature. Kept, as spawns change only with the database.
    std::vector<Spot> const& SpotsOf(uint32 entry);

    // Its spawns, or for a creature that has none because a fight, a script, or a quest calls it, where that is (JournalTofuSummonedHomes.h): the places of what calls it, or a spot without coordinates in its instance. Empty when neither is known. Kept.
    std::vector<Spot> const& HomesOf(uint32 entry);

    // The same for a creature of any kind, at most so many of its spawns, spread over them all. Not kept.
    std::vector<Spot> SomeSpotsOf(uint32 entry, std::size_t most);

    // The side that alone deals with a creature: 1 Alliance, 2 Horde, 0 both.
    uint8 SideOf(uint32 entry);

    // The progression stages at which a spot is there: from the first until the second, 255 for good.
    struct Stages { uint8 from = 0; uint8 until = 255; };

    // Those of a spot, whatever the character's own stage, past ones too. None when the character never deals with it. bothSides as below.
    std::optional<Stages> StagesAt(Player* player, Spot const& spot, bool bothSides = false);

    // The stage the character sees a spot from, its zone's, its script's, and its phase's: past the character's own when it is still to come. None when the character never sees it, now or later. bothSides: vendors of the other faction count too.
    std::optional<uint8> StageOf(Player* player, Spot const& spot, bool bothSides = false);

    // Whether a vendor is there now: at a place, not there for now (an event, or who holds something), gone for good (a progression stage or an arena season that is over), or without any place.
    enum class Why : uint8 { Here, Absent, Gone, Unreachable };

    // A place of a vendor in whatever state. reason: what the addon words, "-" for none (J.VendorWhy, CoreVendorGoods.lua). byStage: gone because the character is past its stages. A vendor without any place has one spot of all zeroes.
    struct Place
    {
        Spot spot{};
        Stages stages;
        Why why = Why::Here;
        bool byStage = false;
        std::string reason = "-";
    };

    // Every place of a vendor, as it is now for the character; never empty for a creature that exists. running(event) makes an event's spots count as there whatever the date.
    std::vector<Place> PlacesOf(Player* player, uint32 entry, std::function<bool(int32)> const& running = {});

    // Whether the character can talk to a vendor: not one of the other faction, and not a hostile one.
    bool TalksTo(Player* player, uint32 entry);

    // Vendors a player can't tell apart are one row: those of a zone (or an instance) with the same name and title.
    std::string PlaceName(Spot const& spot);

    // A standing a vendor asks for before it sells an item: the item's own, the one its place in the vendor's list asks for, or the one that opens the list. rank: a ReputationRank. freeRaces: the races (RACEMASK bits) that need none.
    struct Need
    {
        uint32 faction = 0;
        uint8 rank = 0;
        uint32 freeRaces = 0;
    };

    // Several: any one of them, unless TogetherAt says that the vendor wants them all. Kept.
    std::vector<Need> const& NeedsOf(uint32 vendor, uint32 item);

    // The standings that a vendor's list asks for all at once; empty when one is enough. Kept.
    std::vector<Need> const& TogetherAt(uint32 vendor);

    // The recipe an item teaches: its profession and its spell, 0 and 0 for none.
    std::pair<uint32, uint32> RecipeOf(ItemTemplate const& proto);

    // What each faction's standing buys, or its coin, and the spawned vendors that sell it. Kept.
    struct Goods { std::set<uint32> vendors; std::set<uint32> items; };
    using FactionGoods = std::map<uint32, Goods>;
    FactionGoods const& GoodsByFaction();

    // Flags a vendor's row on the character's map, the nearest of its places: one that is there now before an absent or gone one, and one the character can see before a locked one. counts(entry) says whether another vendor of the row sells what is asked for. place: the PlaceName of the row, for a vendor that stands in several; empty, or one it doesn't stand in, for any.
    // Returns the end of the answer: <ok|none>:<where>:<zone>:<x>:<y>, x and y in tenths of a percent of the zone's map, the zone 0 where there is none.
    std::string Flag(Player* player, uint32 entry, std::function<bool(uint32)> const& counts, std::string_view place = {});
}

void AddJournalTofuVendorGoods();

#endif
