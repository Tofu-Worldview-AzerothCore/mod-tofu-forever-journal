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
#include <optional>
#include <string>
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

    // The side that alone deals with a creature: 1 Alliance, 2 Horde, 0 both.
    uint8 SideOf(uint32 entry);

    // The stage the character sees a spot from, its zone's, its script's, and its phase's: past the character's own when it is still to come. None when the character never sees it, now or later. bothSides: vendors of the other faction count too.
    std::optional<uint8> StageOf(Player* player, Spot const& spot, bool bothSides = false);

    // Vendors a player can't tell apart are one row: those of a zone (or an instance) with the same name and title.
    std::string PlaceName(Spot const& spot);

    // Flags a vendor's row on the character's map, the nearest of its spots, one the character can see now before a locked one. counts(entry) says whether another vendor of the row sells what is asked for. Returns where it is, empty when it stands nowhere.
    std::string Flag(Player* player, uint32 entry, std::function<bool(uint32)> const& counts, bool bothSides = false);
}

void AddJournalTofuVendorGoods();

#endif
