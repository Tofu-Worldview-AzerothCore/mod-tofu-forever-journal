/*
 * mod-forever-journal, Tofu Worldview fork: where to spend honor and arena points, server side (Chris, 2026-12-25). Addon side: pg:PointsCard and P.LoadVendors (addon/Journal/TofuPvp.lua), used by World (honor) and Arena (arena points).
 *
 *   PVPV:<req>:<H|P>          -> PVPVR:<req>:<rows>, PVPVD rows, PVPVE: the vendors whose goods cost honor (H) or arena points (P)
 *       V,<vendor>,<goods that cost it>,<stage locked 0/1>,<stage>,<zone>,<name>,<title>       sorted by zone, then name; one row for vendors of one zone with the same name and title, the goods those of all of them
 *   PVPV:<req>:<H|P>:<vendor>[:<zone name>] -> PVPVR:<req>:<ok|none>:<where>:<zone>:<x>:<y>, PVPVE (the place as VNDM's answer has it): flags the vendor on the world map, the nearest one when it, or another of its row, stands in several places
 *
 * Listed: vendors spawned in the world now (a game event's only while it runs: the arena seasons have their own), not of the enemy faction or hostile to the character. The core's vendor lists are read, so the database decides, not this file. Where they stand and from which stage: JournalTofuVendorGoods.h.
 * A spawn mod-individual-progression hides is left out when the character is past its stages or its arena season is not the live one, and is listed as locked when its stage is still to come: the arena seasons' vendors all stand on one spot, and only the season of IndividualProgression.WotLK.ArenaSeason (or TBC.ArenaSeason) shows.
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
#include <optional>
#include <set>
#include <tuple>

namespace
{
    using namespace Journal;

    // A vendor of mod-tofu-buff-vendor and the vendor lists it opens, first to last.
    struct TwinkVendor { uint32 entry; uint32 firstList; uint32 lastList; };
    constexpr TwinkVendor TWINK_VENDORS[] =
    {
        { 900044, 900045, 900053 }, // Perrin Gravecamp: Slot1 to Slot9
        { 900091, 900054, 900057 }, // Victor Flagg: Slot10 to Slot13
    };

    // Adds the goods of a vendor list that cost honor, or arena points.
    void AddGoods(uint32 list, bool arena, std::set<uint32>& out)
    {
        if (VendorItemData const* goods = sObjectMgr->GetNpcVendorItemList(list))
            for (VendorItem const* item : goods->m_items)
                if (ItemExtendedCostEntry const* cost = item && item->ExtendedCost ? sItemExtendedCostStore.LookupEntry(item->ExtendedCost) : nullptr)
                    if (arena ? cost->reqarenapoints : cost->reqhonorpoints)
                        out.insert(item->item);
    }

    std::set<uint32> Goods(uint32 entry, bool arena)
    {
        std::set<uint32> out;
        for (TwinkVendor const& v : TWINK_VENDORS)
            if (v.entry == entry)
            {
                for (uint32 list = v.firstList; list <= v.lastList; ++list)
                    AddGoods(list, arena, out);
                return out;
            }
        AddGoods(entry, arena, out);
        return out;
    }

    // Every vendor that takes honor, or arena points.
    std::vector<uint32> Takers(bool arena)
    {
        std::vector<uint32> out;
        for (auto const& [entry, t] : *sObjectMgr->GetCreatureTemplates())
            if (!Goods(entry, arena).empty())
                out.push_back(entry);
        std::sort(out.begin(), out.end());
        return out;
    }

    void Flag(Player* player, std::string const& req, uint32 entry, bool arena, std::string_view place)
    {
        Send(player, "PVPVR:" + req + ":" + Vendors::Flag(player, entry, [arena](uint32 vendor) { return !Goods(vendor, arena).empty(); }, false, place));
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
            Flag(player, req, vendor, kind == 'P', PvpWire::Field(args, 2));
            return;
        }

        // By zone, name, and title, so vendors a player can't tell apart are one row.
        struct Row { uint32 vendor; uint8 stage; std::set<uint32> goods; };
        std::map<std::tuple<std::string, std::string, std::string>, Row> sorted;
        for (uint32 entry : Takers(kind == 'P'))
        {
            std::set<uint32> const goods = Goods(entry, kind == 'P');
            CreatureTemplate const* t = sObjectMgr->GetCreatureTemplate(entry);
            for (Vendors::Spot const& s : Vendors::SpotsOf(entry))
            {
                std::optional<uint8> const stage = Vendors::StageOf(player, s);
                if (!stage)
                    continue;
                auto const [itr, added] = sorted.try_emplace({ Vendors::PlaceName(s), t->Name, t->SubName }, Row{ entry, *stage, {} });
                Row& row = itr->second;
                // the row is open as soon as one of its vendors is
                if (*stage < row.stage)
                {
                    row.vendor = entry;
                    row.stage = *stage;
                }
                row.goods.insert(goods.begin(), goods.end());
            }
        }
        std::vector<std::string> rows;
        for (auto const& [key, row] : sorted)
        {
            auto const& [zone, name, title] = key;
            rows.push_back("V," + std::to_string(row.vendor) + "," + std::to_string(row.goods.size()) + "," + (Era::Locked(player, row.stage) ? "1" : "0") + "," + std::to_string(row.stage)
                + "," + Escape(zone, 40) + "," + Escape(name, 40) + "," + Escape(title.empty() ? std::string("-") : title, 40));
        }
        Send(player, "PVPVR:" + req + ":" + std::to_string(rows.size()));
        SendRows(player, "PVPVD:" + req, rows);
        Send(player, "PVPVE:" + req);
    }
}
