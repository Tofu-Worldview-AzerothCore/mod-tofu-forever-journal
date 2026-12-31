/*
 * mod-forever-journal, Tofu Worldview fork: the helpers of JournalShared.h.
 *
 * Released under the MIT License.
 */

#include "JournalShared.h"

#include "AchievementMgr.h"
#include "DBCStores.h"
#include "DatabaseEnv.h"
#include "Item.h"
#include "Journal.h"
#include "JournalSources.h"
#include "JournalTofuGoals.h"
#include "MapMgr.h"
#include "ObjectAccessor.h"
#include "ObjectMgr.h"
#include "Player.h"
#include "SpellInfo.h"
#include "SpellMgr.h"
#include "StringFormat.h"
#include "World.h"
#include <algorithm>
#include <cmath>
#include <cstdlib>

#if __has_include("PlayerbotMgr.h")
#include "PlayerbotMgr.h"
#define TOFU_SHARED_HAS_PLAYERBOTS 1
#endif

namespace Journal::Shared
{
    bool PlayedByBot(Player* player)
    {
#ifdef TOFU_SHARED_HAS_PLAYERBOTS
        if (PlayerbotsMgr::instance().GetPlayerbotAI(player))
            return true;
#endif
        return IsBot(player);
    }

    AreaTableEntry const* TopArea(uint32 areaId)
    {
        AreaTableEntry const* area = areaId ? sAreaTableStore.LookupEntry(areaId) : nullptr;
        for (uint8 i = 0; area && area->zone && i < 4; ++i)
            if (AreaTableEntry const* parent = sAreaTableStore.LookupEntry(area->zone))
                area = parent;
            else
                break;
        return area;
    }

    uint32 TopZone(uint32 areaId)
    {
        AreaTableEntry const* area = TopArea(areaId);
        return area ? area->ID : 0;
    }

    uint32 ZoneAt(uint32 map, float x, float y, float z, uint32* areaOut)
    {
        static uint32 computed = 0;
        MapEntry const* entry = sMapStore.LookupEntry(map);
        if (!entry || entry->Instanceable())
            return 0;
        uint32 zone = 0;
        uint32 area = 0;
        sMapMgr->GetZoneAndAreaId(PHASEMASK_NORMAL, zone, area, map, x, y, z);
        if (++computed % 50 == 0)
            ++World::m_worldLoopCounter;
        if (areaOut)
            *areaOut = area;
        return zone;
    }

    std::pair<uint8, uint8> ErasOfPhases(uint32 phaseMask)
    {
        constexpr uint32 VANILLA = 4194304, TBC = 8388608, WOTLK = 16777216;
        if (!Era::On() || !phaseMask || (phaseMask & ~(VANILLA | TBC | WOTLK)))
            return { 0, 255 };
        return { phaseMask & VANILLA ? uint8(0) : phaseMask & TBC ? Era::TBC : Era::WOTLK, phaseMask & WOTLK ? uint8(255) : phaseMask & TBC ? Era::WOTLK : Era::TBC };
    }

    bool ZonePercent(uint32 zone, float x, float y, float& zx, float& zy)
    {
        zx = x;
        zy = y;
        if (zone == 4395) // Dalaran has no box in WorldMapArea.dbc: its streets' is DungeonMap.dbc 27's
        {
            zx = (1052.51f - y) / (1052.51f - 222.495f) * 100.0f;
            zy = (6066.67f - x) / (6066.67f - 5513.33f) * 100.0f;
            return true;
        }
        if (!zone)
            return false;
        Map2ZoneCoordinates(zx, zy, zone);
        return zx != x || zy != y; // unchanged: the zone has no map
    }

    std::vector<std::string> GroundRows(uint32 zone, std::vector<std::pair<float, float>> const& spots)
    {
        std::vector<std::pair<int32, int32>> kept;
        for (auto const& [wx, wy] : spots)
        {
            float x = 0.0f, y = 0.0f;
            if (!ZonePercent(zone, wx, wy, x, y) || x < 0.0f || x > 100.0f || y < 0.0f || y > 100.0f)
                continue;
            std::pair<int32, int32> const at(int32(std::lround(x * 10.0f)), int32(std::lround(y * 10.0f)));
            constexpr int32 CLOSE = 12;
            if (std::none_of(kept.begin(), kept.end(), [&](auto const& o) { return std::abs(o.first - at.first) < CLOSE && std::abs(o.second - at.second) < CLOSE; }))
                kept.push_back(at);
        }
        constexpr std::size_t PER_ROW = 14; // of at most 10 characters each: well under a message
        std::vector<std::string> rows;
        for (std::size_t i = 0; i < kept.size(); ++i)
        {
            if (i % PER_ROW == 0)
                rows.emplace_back();
            rows.back() += Acore::StringFormat("{}{}_{}", rows.back().empty() ? "" : "_", kept[i].first, kept[i].second);
        }
        return rows;
    }

    namespace
    {
        bool CountsForItemLevel(uint8 slot)
        {
            return slot < EQUIPMENT_SLOT_END && slot != EQUIPMENT_SLOT_BODY && slot != EQUIPMENT_SLOT_TABARD;
        }
    }

    uint32 WornItemLevel(Player* player)
    {
        uint32 sum = 0;
        uint32 count = 0;
        for (uint8 slot = EQUIPMENT_SLOT_START; slot < EQUIPMENT_SLOT_END; ++slot)
            if (CountsForItemLevel(slot))
                if (Item* item = player->GetItemByPos(INVENTORY_SLOT_BAG_0, slot))
                {
                    sum += item->GetTemplate()->ItemLevel;
                    ++count;
                }
        return count ? sum / count : 0;
    }

    std::string WornItemsQuery(std::vector<uint32> const& characters)
    {
        std::string guids = "0";
        for (uint32 guid : characters)
            guids += "," + std::to_string(guid);
        return Acore::StringFormat("SELECT CAST(ci.`guid` AS UNSIGNED), CAST(ci.`slot` AS UNSIGNED), CAST(ii.`itemEntry` AS UNSIGNED) FROM `character_inventory` ci JOIN `item_instance` ii ON ii.`guid` = ci.`item` WHERE ci.`bag` = 0 AND ci.`slot` < {} AND ci.`guid` IN ({})", uint32(EQUIPMENT_SLOT_END), guids);
    }

    std::unordered_map<uint32, uint32> WornItemLevels(QueryResult result)
    {
        std::unordered_map<uint32, std::pair<uint32, uint32>> sums;   // character -> (sum, count)
        if (result)
            do
            {
                Field* f = result->Fetch();
                if (!CountsForItemLevel(uint8(f[1].Get<uint64>())))
                    continue;
                if (ItemTemplate const* proto = sObjectMgr->GetItemTemplate(uint32(f[2].Get<uint64>())))
                {
                    auto& [sum, count] = sums[uint32(f[0].Get<uint64>())];
                    sum += proto->ItemLevel;
                    ++count;
                }
            } while (result->NextRow());
        std::unordered_map<uint32, uint32> out;
        for (auto const& [guid, s] : sums)
            out[guid] = s.first / s.second;
        return out;
    }

    bool IsMarked(std::string const& name, std::initializer_list<char const*> anywhere, std::initializer_list<char const*> atStart)
    {
        std::string const lower = Lower(name);
        for (char const* mark : anywhere)
            if (lower.find(mark) != std::string::npos)
                return true;
        for (char const* start : atStart)
            if (lower.rfind(start, 0) == 0)
                return true;
        return name.empty();
    }

    std::string Fit(std::string const& text, std::size_t limit)
    {
        std::string out = Escape(text, limit);
        if (out.size() <= limit)
            return out;
        std::size_t cut = limit;
        if (out[cut - 1] == '%')
            cut -= 1;
        else if (out[cut - 2] == '%')
            cut -= 2;
        while (cut > 0 && (uint8(out[cut]) & 0xC0) == 0x80)
            --cut;
        out.resize(cut);
        return out;
    }

    void AddOfferedQuests(std::unordered_set<uint32>& quests)
    {
        for (uint32 i = 0; i < sSpellMgr->GetSpellInfoStoreSize(); ++i)
            if (SpellInfo const* spell = sSpellMgr->GetSpellInfo(i))
                for (SpellEffectInfo const& eff : spell->Effects)
                    if (eff.Effect == SPELL_EFFECT_QUEST_START && eff.MiscValue > 0)
                        quests.insert(uint32(eff.MiscValue));
        if (QueryResult result = WorldDatabase.Query("SELECT CAST(action_param1 AS UNSIGNED) FROM smart_scripts WHERE action_type = 7"))
            do
            {
                quests.insert(uint32(result->Fetch()[0].Get<uint64>())); // SMART_ACTION_OFFER_QUEST
            } while (result->NextRow());
    }

    void NeedCriterion(std::string& wrong, uint32 criterion, uint32 achievement, uint32 type, uint32 asset)
    {
        AchievementCriteriaEntry const* c = sAchievementCriteriaStore.LookupEntry(criterion);
        if (sAchievementStore.LookupEntry(achievement) && c && c->referredAchievement == achievement && c->requiredType == type && c->kill_creature.creatureID == asset && (type != ACHIEVEMENT_CRITERIA_TYPE_KILL_CREATURE || sAchievementMgr->GetCriteriaDataSet(c)))
            return;
        wrong += (wrong.empty() ? "" : ", ") + std::to_string(achievement) + " (criterion " + std::to_string(criterion) + ")";
    }

    void NeedMadeUpCriterion(std::string& wrong, uint32 criterion, uint32 achievement)
    {
        NeedCriterion(wrong, criterion, achievement, ACHIEVEMENT_CRITERIA_TYPE_KILL_CREATURE, Goals::MadeUpAsset(criterion));
    }

    void ForPlayersInWorld(std::vector<uint32> const& characters, void (*check)(Player*))
    {
        for (uint32 character : characters)
            if (Player* player = ObjectAccessor::FindPlayerByLowGUID(character); player && player->IsInWorld() && !player->IsBeingTeleported())
                check(player);
    }

    bool Timer::Due(uint32 diff)
    {
        _elapsed += diff;
        if (_elapsed < _period || !GetConfig().enabled)
            return false;
        _elapsed = 0;
        return true;
    }
}
