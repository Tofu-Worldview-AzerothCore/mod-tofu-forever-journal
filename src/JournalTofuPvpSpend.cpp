/*
 * mod-forever-journal, Tofu Worldview fork: where to spend honor and arena points, and where Arena Organizers stand, server side (Chris, 2026-12-25 and 2026-12-30). Addon side: pg:PointsCard and P.LoadVendors (addon/Journal/TofuPvp.lua), used by World (honor) and Arena (arena points and organizers).
 *
 *   PVPV:<req>:<H|P|O>        -> PVPVR:<req>:<rows>, PVPVD rows, PVPVE: the vendors whose goods cost honor (H) or arena points (P), or the Arena Organizers (O), whose goods are 0
 *       V,<vendor>,<goods that cost it>,<stage locked 0/1>,<stage>,<zone>,<name>,<title>,<state>,<side 0 both, 1 Alliance, 2 Horde>,<can talk 0/1>,<the stage it is gone at, 0 for never>,<reason>       sorted by zone, then name; one row for vendors of one zone with the same name, title, and state (Vendors::Why), the goods those of all of them; zone "-" for one without any place
 *   PVPV:<req>:<H|P|O>:<vendor>[:<zone name>] -> PVPVR:<req>:<ok|none>:<where>:<zone>:<x>:<y>, PVPVE (the place as VNDM's answer has it): flags the vendor on the world map, the nearest one when it, or another of its row, stands in several places
 *
 * Listed: every vendor of the points, of both factions and in every state (Vendors::PlacesOf): there now, absent, gone, or never placed. The core's vendor lists are read, so the database decides, not this file. Where they stand and from which stage: JournalTofuVendorGoods.h.
 * A spawn whose stage is still to come is locked; one whose stage or arena season is over is listed as gone: the arena seasons' vendors all stand on one spot, and only the season of IndividualProgression.WotLK.ArenaSeason (or TBC.ArenaSeason) is there.
 * An Arena Organizer is a petitioner that isn't a tabard designer, as the core's petition handler tells arena charters from guild charters. Those of the Arena Tournament event stand near every starting area and capital while it runs, and share one name: one row a zone.
 * GM Island's two twink vendors that take honor (mod-tofu-buff-vendor) keep their goods in vendor lists of their own numbers, which only that module opens; those are read as theirs (TWINK_VENDORS).
 *
 * Released under the MIT License.
 */

#include "JournalTofuPvpSpend.h"

#include "Creature.h"
#include "DBCStores.h"
#include "Journal.h"
#include "JournalSources.h"
#include "JournalTofuPvpWire.h"
#include "JournalTofuVendorGoods.h"
#include "ObjectMgr.h"
#include "Player.h"
#include <algorithm>
#include <map>
#include <set>
#include <tuple>

namespace
{
    using namespace Journal;

    constexpr char ORGANIZERS = 'O'; // a kind of PvpWire::Points

    // A vendor of mod-tofu-buff-vendor and the vendor lists it opens, first to last.
    struct TwinkVendor { uint32 entry; uint32 firstList; uint32 lastList; };
    constexpr TwinkVendor TWINK_VENDORS[] =
    {
        { 900044, 900045, 900053 }, // Perrin Gravecamp: Slot1 to Slot9
        { 900091, 900054, 900057 }, // Victor Flagg: Slot10 to Slot13
    };

    // Adds the goods of a vendor list that cost honor, or arena points.
    void AddGoods(uint32 list, char kind, std::set<uint32>& out)
    {
        if (VendorItemData const* goods = sObjectMgr->GetNpcVendorItemList(list))
            for (VendorItem const* item : goods->m_items)
                if (ItemExtendedCostEntry const* cost = item && item->ExtendedCost ? sItemExtendedCostStore.LookupEntry(item->ExtendedCost) : nullptr)
                    if (kind == 'P' ? cost->reqarenapoints : cost->reqhonorpoints)
                        out.insert(item->item);
    }

    // What a vendor sells for the points; nothing for organizers.
    std::set<uint32> Goods(uint32 entry, char kind)
    {
        std::set<uint32> out;
        if (kind == ORGANIZERS)
            return out;
        for (TwinkVendor const& v : TWINK_VENDORS)
            if (v.entry == entry)
            {
                for (uint32 list = v.firstList; list <= v.lastList; ++list)
                    AddGoods(list, kind, out);
                return out;
            }
        AddGoods(entry, kind, out);
        return out;
    }

    // Whether a creature belongs on the list of a kind.
    bool Listed(uint32 entry, char kind)
    {
        if (kind != ORGANIZERS)
            return !Goods(entry, kind).empty();
        CreatureTemplate const* t = sObjectMgr->GetCreatureTemplate(entry);
        return t && (t->npcflag & UNIT_NPC_FLAG_PETITIONER) && !(t->npcflag & UNIT_NPC_FLAG_TABARDDESIGNER);
    }

    // Every creature of a kind.
    std::vector<uint32> Takers(char kind)
    {
        std::vector<uint32> out;
        for (auto const& [entry, t] : *sObjectMgr->GetCreatureTemplates())
            if (Listed(entry, kind))
                out.push_back(entry);
        std::sort(out.begin(), out.end());
        return out;
    }

    void Flag(Player* player, std::string const& req, uint32 entry, char kind, std::string_view place)
    {
        Send(player, "PVPVR:" + req + ":" + Vendors::Flag(player, entry, [kind](uint32 vendor) { return Listed(vendor, kind); }, place));
        Send(player, "PVPVE:" + req);
    }
}

namespace Journal::PvpSpend
{
    void Handle(Player* player, std::string const& req, std::vector<std::string_view> const& args)
    {
        char const kind = PvpWire::Points(args);
        if (!kind)
        {
            SendError(player, req, "points");
            return;
        }
        uint32 vendor = 0;
        if (std::string_view const field = PvpWire::Vendor(args); !field.empty())
        {
            if (!ParseUInt(field, vendor))
                vendor = 0;
            Flag(player, req, vendor, kind, PvpWire::Field(args, 2));
            return;
        }

        // By zone, name, title, and state, so vendors a player can't tell apart are one row.
        struct Row { uint32 vendor = 0; uint8 stage = 0; uint8 until = 0; uint8 side = 0; bool talk = false; std::string reason; std::set<uint32> goods; };
        std::map<std::tuple<std::string, std::string, std::string, Vendors::Why>, Row> sorted;
        for (uint32 entry : Takers(kind))
        {
            std::set<uint32> const goods = Goods(entry, kind);
            CreatureTemplate const* t = sObjectMgr->GetCreatureTemplate(entry);
            uint8 const side = Vendors::SideOf(entry);
            bool const talk = Vendors::TalksTo(player, entry);
            for (Vendors::Place const& p : Vendors::PlacesOf(player, entry))
            {
                auto const [itr, added] = sorted.try_emplace({ p.why == Vendors::Why::Unreachable ? std::string() : Vendors::PlaceName(p.spot), t->Name, t->SubName, p.why }, Row{ entry, p.stages.from, p.stages.until, side, talk, p.reason, {} });
                Row& row = itr->second;
                // the row is open as soon as one of its vendors is, and is the one the character can talk to
                if (p.stages.from < row.stage || (talk && !row.talk))
                {
                    row.vendor = entry;
                    row.stage = std::min(row.stage, p.stages.from);
                    row.reason = p.reason;
                }
                row.talk = row.talk || talk;
                row.until = std::max(row.until, p.stages.until);
                if (row.side != side)
                    row.side = 0;
                row.goods.insert(goods.begin(), goods.end());
            }
        }
        std::vector<std::string> rows;
        for (auto const& [key, row] : sorted)
        {
            auto const& [zone, name, title, why] = key;
            rows.push_back("V," + std::to_string(row.vendor) + "," + std::to_string(row.goods.size()) + "," + (Era::Locked(player, row.stage) ? "1" : "0") + "," + std::to_string(row.stage)
                + "," + Escape(zone, 40) + "," + Escape(name, 40) + "," + Escape(title, 40) + "," + std::to_string(uint32(why)) + "," + std::to_string(uint32(row.side)) + "," + (row.talk ? "1" : "0") + "," + std::to_string(row.until == 255 ? 0u : uint32(row.until)) + "," + row.reason);
        }
        Send(player, "PVPVR:" + req + ":" + std::to_string(rows.size()));
        SendRows(player, "PVPVD:" + req, rows);
        Send(player, "PVPVE:" + req);
    }
}
