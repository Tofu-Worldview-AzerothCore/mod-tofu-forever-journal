/*
 * mod-forever-journal, Tofu Worldview fork: the Compendium (Professions, R8; Chris, 2026-12-26), one of every trade good in a slot of its own, on a map of how materials turn into each other. Addon side: addon/Journal/TofuCompendium.lua. Which items are in it, on which page, and what stands behind what: JournalTofuCompendiumRules.h. How an item goes into its slot and comes out: JournalTofuSlots.h; the slots are the account's.
 *
 * In it are the trade goods and everything else a recipe takes that is no gear (Chris, 2027-01-01). Everything is worked out at startup from the server's own data: the items something gives (the collections' source lookup, and here disenchanting, prospecting, and milling, which that lookup doesn't read), the recipes somebody can learn (JournalTofuProfessions.h), the items that combine on use, and the prospecting and milling loot.
 *
 *   CMPI:<req>              -> CMPIR:<req>:<rows>:<stamp>, CMPID rows, CMPIE    what is in it; the addon keeps it until the stamp changes
 *       I,<item>,<page>,<expansion>,<group>,<quality>,<era>,<uses>,<parent>,<set>,<low>,<high>,<band>,<name>   in the order of the pages; page, expansion, group, parent, set, the levels it is used at (0 when unknown), and their band as in the rules (expansion 4: never released, outside every count); uses: how many rows CMPU has for it; era: mod-individual-progression's state it opens at
 *       W,<via>,<skill>,<item made>,<how many>,<item>*<count>[/...],<recipe>,<item>[/...]   a recipe (S), transmute (T), or combine (U, recipe 0) between materials; the last: which of them turn into it (- for none), the others only go along
 *       L,<via>,<item>,<item>[/...]   what milling (M) or prospecting (P) the first can give
 *   CMPL:<req>              -> CMPLR:<req>:<rows>:<stamp>, CMPLD rows, CMPLE    the account's slots, and what this character could put in
 *       F,<item>,<guid>,<name>,<unix time>   a filled slot, and who filled it
 *       H,<item>,<count>,<B/K>    an empty slot's item this character has: how many with the bank, and whether one is in the bags (B) or only in the bank (K)
 *   CMPH:<req>              -> CMPHR:<req>:<rows>, CMPHD rows, CMPHE    H,<item>,<name>: another character of the account that has the item of an empty slot
 *   CMPP:<req>:<item>       -> CMPPR:<req>:0:<ok|err>:<message>, CMPPE    put one in, from the bags or the bank, wherever the character stands
 *   CMPA:<req>:<page>:<spares 0/1>  -> CMPAR:<req>:0:<ok|err>:<how many, or why not>, CMPAE    put in one of each, of a page (0: every page; 100 and a band: every item of those levels); spares: only of what the character has two of or more. Only items of its last CMPL answer, so nothing goes in that the player was not shown.
 *   CMPW:<req>:<item>       -> CMPWR:<req>:0:<ok|err>:<message>, CMPWE    take it out
 *   CMPS:<req>:<item>       -> CMPSR:<req>:<rows>, CMPSD rows, CMPSE    sources the W command doesn't know
 *       D,<quality>,<lowest item level>,<highest>    disenchanted from armor and weapons
 *   CMPU:<req>:<item>       -> CMPUR:<req>:<rows>, CMPUD rows, CMPUE    what it is a reagent for: every recipe that takes it but the ones that turn it into another material (W), the highest skill first
 *       U,<skill>,<recipe>,<item made, 0 for an enchant or rune>,<how many of it>,<learned at>,<name>[/...]   the characters of the account that know it, at most 5, - for nobody
 *
 * Released under the MIT License.
 */

#include "JournalTofuCompendiumRules.h"

#include "Journal.h"
#include "JournalAccount.h"
#include "JournalSources.h"
#include "JournalTofu.h"
#include "JournalTofuProfessions.h"
#include "JournalTofuSlots.h"
#include "CreatureData.h"
#include "DatabaseEnv.h"
#include "ItemTemplate.h"
#include "Log.h"
#include "ObjectMgr.h"
#include "Player.h"
#include "SharedDefines.h"
#include "SpellInfo.h"
#include "SpellMgr.h"
#include "WorldScript.h"
#include "WorldSession.h"
#include <algorithm>
#include <map>
#include <set>
#include <string>
#include <tuple>
#include <unordered_map>
#include <unordered_set>
#include <vector>

namespace
{
    using namespace Journal;
    using namespace Journal::Compendium;

    // Journal::Sources::SourceBits
    constexpr uint32 SRC_CRAFTED = 0x10;
    constexpr uint32 SRC_VENDORS = 0x1 | 0x100;     // a vendor, or an event's
    constexpr std::size_t MAX_KNOWN_NAMES = 5;      // of who knows a recipe

    std::vector<uint32> sItems;                     // every item with a slot, in the order of the pages
    struct Where { Page page; Band band; };
    std::unordered_map<uint32, Where> sPages;
    constexpr uint32 BAND_PAGE = 100;               // CMPA's page for a band: this and the band
    std::vector<std::string> sRows;                 // the CMPI answer
    std::string sStamp = "0";
    std::unordered_map<uint32, std::map<uint32, std::pair<uint32, uint32>>> sDisenchanted;     // item -> quality -> item levels

    // A recipe that takes a trade good and makes no other one: what the item is a reagent for.
    struct Use { uint32 skill; uint32 spell; uint32 made; uint32 count; uint32 learnAt; };
    std::unordered_map<uint32, std::vector<Use>> sUses;

    // What each character was last told it could put in (CMPL). World thread only.
    std::unordered_map<uint32, std::set<uint32>> sShown;

    bool HasSlot(uint32 item) { return sPages.count(item) != 0; }
    Slots::Store sStore{ "mod_forever_journal_tofu_professions_compendium", HasSlot, "Compendium slot" };

    // Which skill has the most recipes that take an item, by item. From the DBC stores, because the source lookup asks before the recipe list is built.
    std::unordered_map<uint32, uint32> const& Reagents()
    {
        static std::unordered_map<uint32, uint32> const most = []
        {
            std::map<uint32, std::map<uint32, std::set<uint32>>> uses;  // item -> skill -> recipes
            for (uint32 i = 0; i < sSkillLineAbilityStore.GetNumRows(); ++i)
            {
                SkillLineAbilityEntry const* ability = sSkillLineAbilityStore.LookupEntry(i);
                if (!ability || std::none_of(std::begin(Recipes::PROFESSIONS), std::end(Recipes::PROFESSIONS), [ability](Recipes::Profession const& p) { return p.skill == ability->SkillLine; }))
                    continue;
                SpellInfo const* info = sSpellMgr->GetSpellInfo(ability->Spell);
                if (!info || !info->HasAttribute(SPELL_ATTR0_IS_TRADESKILL) || Recipes::ListedMissing(info->Id))
                    continue;
                for (uint8 r = 0; r < MAX_SPELL_REAGENTS; ++r)
                    if (info->Reagent[r] > 0 && info->ReagentCount[r])
                        uses[uint32(info->Reagent[r])][ability->SkillLine].insert(info->Id);
            }
            std::unordered_map<uint32, uint32> out;
            for (auto const& [item, skills] : uses)
                out[item] = std::max_element(skills.begin(), skills.end(), [](auto const& a, auto const& b) { return a.second.size() < b.second.size(); })->first;
            return out;
        }();
        return most;
    }

    // crafted: the items a recipe makes, once they are known; before that nothing counts as bought, which changes the page and never whether there is one.
    Material MaterialOf(ItemTemplate const& item, std::unordered_set<uint32> const* crafted = nullptr)
    {
        Material m;
        m.id = item.ItemId;
        m.name = item.Name1;
        m.itemClass = item.Class;
        m.subClass = item.SubClass;
        m.itemLevel = item.ItemLevel;
        m.quality = item.Quality;
        m.gemProperties = item.GemProperties;
        m.worn = item.InventoryType != INVTYPE_NON_EQUIP && item.InventoryType != INVTYPE_BAG;
        if (auto const itr = Reagents().find(item.ItemId); itr != Reagents().end())
            m.usedBy = itr->second;
        m.sold = crafted && !crafted->count(item.ItemId) && (Sources::SourceBits(Sources::KIND_ITEM, item.ItemId) & SRC_VENDORS);
        std::tie(m.page, m.group) = PageOf(m);
        m.expansion = ExpansionOf(m);
        return m;
    }

    // A loot table with its references followed: loot ID -> items.
    using LootItems = std::unordered_map<uint32, std::set<uint32>>;
    LootItems ReadLoot(char const* table)
    {
        LootItems out;
        std::unordered_map<uint32, std::set<uint32>> refs;      // loot ID -> references
        std::set<uint32> open;
        auto read = [](QueryResult result, LootItems& items, std::unordered_map<uint32, std::set<uint32>>& links, std::set<uint32>& next)
        {
            if (result)
                do
                {
                    Field* f = result->Fetch();
                    uint32 const entry = uint32(f[0].Get<uint64>());
                    if (uint32 const ref = uint32(f[2].Get<uint64>()))
                    {
                        links[entry].insert(ref);
                        next.insert(ref);
                    }
                    else
                        items[entry].insert(uint32(f[1].Get<uint64>()));
                } while (result->NextRow());
        };
        read(WorldDatabase.Query("SELECT CAST(`Entry` AS UNSIGNED), CAST(`Item` AS UNSIGNED), CAST(ABS(`Reference`) AS UNSIGNED) FROM `{}`", table), out, refs, open);

        LootItems refItems;
        std::unordered_map<uint32, std::set<uint32>> refRefs;
        std::set<uint32> seen;
        while (!open.empty())
        {
            std::string ids;
            for (uint32 ref : open)
                if (seen.insert(ref).second)
                    ids += (ids.empty() ? "" : ",") + std::to_string(ref);
            open.clear();
            if (!ids.empty())
                read(WorldDatabase.Query("SELECT CAST(`Entry` AS UNSIGNED), CAST(`Item` AS UNSIGNED), CAST(ABS(`Reference`) AS UNSIGNED) FROM `reference_loot_template` WHERE `Entry` IN ({})", ids), refItems, refRefs, open);
        }
        for (auto const& [entry, links] : refs)
        {
            std::set<uint32> done;
            std::vector<uint32> todo(links.begin(), links.end());
            while (!todo.empty())
            {
                uint32 const ref = todo.back();
                todo.pop_back();
                if (!done.insert(ref).second)
                    continue;
                out[entry].insert(refItems[ref].begin(), refItems[ref].end());
                todo.insert(todo.end(), refRefs[ref].begin(), refRefs[ref].end());
            }
        }
        return out;
    }

    void ReadDisenchanting()
    {
        LootItems const loot = ReadLoot("disenchant_loot_template");
        for (auto const& [id, item] : *sObjectMgr->GetItemTemplateStore())
        {
            if (!item.DisenchantID || (item.Class != ITEM_CLASS_WEAPON && item.Class != ITEM_CLASS_ARMOR))
                continue;
            auto const items = loot.find(item.DisenchantID);
            if (items == loot.end())
                continue;
            for (uint32 gives : items->second)
            {
                auto const [itr, added] = sDisenchanted[gives].try_emplace(item.Quality, item.ItemLevel, item.ItemLevel);
                if (!added)
                    itr->second = { std::min(itr->second.first, item.ItemLevel), std::max(itr->second.second, item.ItemLevel) };
            }
        }
    }

    // Every way one item is made from others: the recipes somebody can learn, and the items that turn into others on use.
    std::vector<Way> ReadWays()
    {
        std::vector<Way> ways;
        for (Recipes::Profession const& p : Recipes::PROFESSIONS)
            for (Recipes::Recipe const& r : Recipes::Of(p.skill))
            {
                if (!r.item || r.missing != Recipes::Missing::NOT || r.reagents.empty())
                    continue;
                Way w;
                SpellInfo const* info = sSpellMgr->GetSpellInfo(r.spell);
                bool const transmute = p.skill == Recipes::ALCHEMY && info && info->SpellName[LOCALE_enUS] && Has(info->SpellName[LOCALE_enUS], "Transmute");
                w.via = transmute ? TRANSMUTE : CRAFT;
                w.skill = p.skill;
                w.out = r.item;
                w.spell = r.spell;
                w.count = r.count;
                for (uint8 i = 0; info && i < MAX_SPELL_REAGENTS; ++i)
                    if (info->Reagent[i] > 0 && info->ReagentCount[i])
                        w.in.emplace_back(uint32(info->Reagent[i]), info->ReagentCount[i]);
                ways.push_back(std::move(w));
            }
        for (auto const& [id, item] : *sObjectMgr->GetItemTemplateStore())
            for (_Spell const& s : item.Spells)
            {
                SpellInfo const* info = s.SpellId > 0 && s.SpellTrigger == ITEM_SPELLTRIGGER_ON_USE ? sSpellMgr->GetSpellInfo(uint32(s.SpellId)) : nullptr;
                if (!info)
                    continue;
                for (SpellEffectInfo const& eff : info->Effects)
                {
                    if (eff.Effect != SPELL_EFFECT_CREATE_ITEM || !eff.ItemType)
                        continue;
                    Way w;
                    w.via = COMBINE;
                    w.out = eff.ItemType;
                    w.count = uint32(std::max(1, eff.BasePoints + 1));
                    // The used item itself goes too when it has a charge to lose.
                    uint32 self = s.SpellCharges < 0 ? 1 : 0;
                    for (uint8 i = 0; i < MAX_SPELL_REAGENTS; ++i)
                        if (info->Reagent[i] > 0 && info->ReagentCount[i])
                        {
                            bool const same = uint32(info->Reagent[i]) == id;
                            w.in.emplace_back(uint32(info->Reagent[i]), info->ReagentCount[i] + (same ? self : 0));
                            if (same)
                                self = 0;
                        }
                    if (self)
                        w.in.emplace_back(id, self);
                    if (!w.in.empty())
                        ways.push_back(std::move(w));
                }
            }
        return ways;
    }

    // What using a trade good does when it does nothing else: it turns some of the item into another trade good. Motes, crystallized and eternal, essences, shards, and scraps.
    std::vector<Conversion> sConversions;
    void ReadConversions()
    {
        for (auto const& [id, item] : *sObjectMgr->GetItemTemplateStore())
        {
            if (item.Class != ITEM_CLASS_TRADE_GOODS || item.InventoryType != INVTYPE_NON_EQUIP || !HasSlot(id))
                continue;
            _Spell const* use = nullptr;
            uint32 spells = 0;
            for (_Spell const& s : item.Spells)
                if (s.SpellId > 0)
                {
                    ++spells;
                    use = &s;
                }
            SpellInfo const* info = spells == 1 && use->SpellTrigger == ITEM_SPELLTRIGGER_ON_USE ? sSpellMgr->GetSpellInfo(uint32(use->SpellId)) : nullptr;
            // No station, tool, or wait: then it is no plain conversion.
            if (!info || info->RequiresSpellFocus || info->Totem[0] || info->Totem[1] || info->TotemCategory[0] || info->TotemCategory[1] || info->RecoveryTime || info->CategoryRecoveryTime || info->StartRecoveryTime || use->SpellCooldown > 0 || use->SpellCategoryCooldown > 0)
                continue;
            Conversion c;
            c.item = id;
            c.spell = info->Id;
            bool plain = true;
            for (SpellEffectInfo const& eff : info->Effects)
                if (eff.Effect == SPELL_EFFECT_CREATE_ITEM && eff.ItemType && !c.out && eff.DieSides <= 1)
                {
                    c.out = eff.ItemType;
                    c.made = uint32(std::max(1, eff.BasePoints + 1));
                }
                else if (eff.Effect)
                    plain = false;
            // The used item itself goes too when it has a charge to lose.
            c.count = use->SpellCharges < 0 ? 1 : 0;
            for (uint8 i = 0; i < MAX_SPELL_REAGENTS; ++i)
                if (info->Reagent[i] > 0 && info->ReagentCount[i])
                {
                    plain = plain && uint32(info->Reagent[i]) == id;
                    c.count += info->ReagentCount[i];
                }
            ItemTemplate const* out = c.out ? sObjectMgr->GetItemTemplate(c.out) : nullptr;
            if (plain && c.count && out && c.out != id && out->Class == ITEM_CLASS_TRADE_GOODS && HasSlot(c.out))
                sConversions.push_back(c);
        }
        std::sort(sConversions.begin(), sConversions.end(), [](Conversion const& a, Conversion const& b) { return a.item < b.item; });
    }

    // Every recipe somebody can learn, enchants and runes too, by what it takes; not for an item that the recipe turns into another one (TurnsInto). The highest skill first.
    // turned: recipe -> those items.
    void ReadUses(std::map<uint32, std::vector<uint32>> const& turned)
    {
        for (Recipes::Profession const& p : Recipes::PROFESSIONS)
            for (Recipes::Recipe const& r : Recipes::Of(p.skill))
            {
                SpellInfo const* info = r.missing == Recipes::Missing::NOT ? sSpellMgr->GetSpellInfo(r.spell) : nullptr;
                if (!info)
                    continue;
                auto const itr = turned.find(r.spell);
                auto const turns = [&](uint32 id) { return itr != turned.end() && std::find(itr->second.begin(), itr->second.end(), id) != itr->second.end(); };
                for (uint8 i = 0; i < MAX_SPELL_REAGENTS; ++i)
                    if (info->Reagent[i] > 0 && info->ReagentCount[i] && HasSlot(uint32(info->Reagent[i])) && !turns(uint32(info->Reagent[i])))
                        sUses[uint32(info->Reagent[i])].push_back({ p.skill, r.spell, r.item, info->ReagentCount[i], r.learnAt });
            }
        for (auto& [item, uses] : sUses)
            std::stable_sort(uses.begin(), uses.end(), [](Use const& a, Use const& b) { return a.learnAt > b.learnAt; });
    }

    std::string Join(std::vector<std::string> const& parts)
    {
        std::string out;
        for (std::string const& part : parts)
            out += (out.empty() ? "" : "/") + part;
        return out;
    }

    // After the source lookup and the recipe list.
    void Build()
    {
        ReadDisenchanting();
        std::vector<Way> const allWays = ReadWays();
        std::vector<Yield> yields;
        for (auto const& [via, table] : { std::pair{ PROSPECT, "prospecting_loot_template" }, std::pair{ MILL, "milling_loot_template" } })
            for (auto const& [in, items] : ReadLoot(table))
                if (!items.empty())
                    yields.push_back({ via, in, { items.begin(), items.end() } });

        std::unordered_set<uint32> given;   // by what the source lookup doesn't read
        for (auto const& [item, by] : sDisenchanted)
            given.insert(item);
        for (Yield const& l : yields)
            given.insert(l.out.begin(), l.out.end());
        std::unordered_set<uint32> crafted;
        for (Way const& w : allWays)
        {
            given.insert(w.out);
            if (w.via != COMBINE)
                crafted.insert(w.out);
        }

        std::vector<Material> materials;
        uint32 unreleased = 0;
        for (auto const& [id, item] : *sObjectMgr->GetItemTemplateStore())
        {
            Material m = MaterialOf(item, &crafted);
            if (m.page == NO_PAGE)
                continue;
            // allWays has the crafts.
            bool const has = given.count(id) || (Sources::SourceBits(Sources::KIND_ITEM, id) & ~SRC_CRAFTED);
            if (!has && UnreleasedPage(id) != NO_PAGE)
            {
                m.expansion = UNRELEASED;
                ++unreleased;
            }
            if (has || m.expansion == UNRELEASED)
            {
                sPages.emplace(id, Where{ m.page, ANY_LEVEL });     // the band once it is known
                materials.push_back(std::move(m));
            }
        }

        std::map<uint32, std::pair<Page, Compendium::Group>> places;
        for (Material const& m : materials)
            places[m.id] = { m.page, m.group };
        std::vector<Way> ways;
        std::map<uint32, std::vector<uint32>> turned;
        for (Way const& w : allWays)
            if (HasSlot(w.out) && std::all_of(w.in.begin(), w.in.end(), [](auto const& in) { return HasSlot(in.first); }))
            {
                ways.push_back(w);
                if (w.spell)
                    turned[w.spell] = TurnsInto(w, places);
            }
        ReadUses(turned);
        Arrange(materials, ways, yields);
        std::map<uint32, Product> products;
        for (Way const& w : allWays)
            if (ItemTemplate const* made = sObjectMgr->GetItemTemplate(w.out))
                products[w.out] = { made->Class == ITEM_CLASS_WEAPON || made->Class == ITEM_CLASS_ARMOR, made->RequiredLevel };
        SetLevels(materials, allWays, products);

        std::string const comma = ",";
        for (Material const& m : materials)
        {
            sItems.push_back(m.id);
            sPages[m.id].band = m.band;
            uint8 const era = m.expansion == NORTHREND ? Era::WOTLK : m.expansion == OUTLAND ? Era::TBC : Era::CLASSIC;
            sRows.push_back("I," + std::to_string(m.id) + comma + std::to_string(uint32(m.page)) + comma + std::to_string(uint32(m.expansion)) + comma + std::to_string(uint32(m.group)) + comma + std::to_string(m.quality) + comma
                + std::to_string(uint32(Era::On() ? std::max(era, Era::Of(Sources::KIND_ITEM, m.id)) : 0)) + comma + std::to_string(sUses.count(m.id) ? sUses[m.id].size() : 0) + comma + std::to_string(m.parent) + comma + std::to_string(m.set) + comma + std::to_string(m.low) + comma + std::to_string(m.high) + comma + std::to_string(uint32(m.band)) + comma + Escape(m.name, 60));
        }
        for (Way const& w : ways)
        {
            std::vector<std::string> in;
            for (auto const& [item, count] : w.in)
                in.push_back(std::to_string(item) + "*" + std::to_string(count));
            std::vector<std::string> turns;
            for (uint32 item : TurnsInto(w, places))
                turns.push_back(std::to_string(item));
            sRows.push_back(std::string("W,") + char(w.via) + comma + std::to_string(w.skill) + comma + std::to_string(w.out) + comma + std::to_string(w.count) + comma + Join(in) + comma + std::to_string(w.spell) + comma + (turns.empty() ? "-" : Join(turns)));
        }
        for (Yield const& l : yields)
        {
            std::vector<std::string> out;
            for (uint32 item : l.out)
                if (HasSlot(item))
                    out.push_back(std::to_string(item));
            if (HasSlot(l.in) && !out.empty())
                sRows.push_back(std::string("L,") + char(l.via) + comma + std::to_string(l.in) + comma + Join(out));
        }
        std::sort(sRows.begin() + std::ptrdiff_t(sItems.size()), sRows.end());  // the stores have no order of their own: the stamp must not change by itself
        uint32 h = 2166136261u;
        for (std::string const& row : sRows)
            for (char c : row)
                h = (h ^ uint8(c)) * 16777619u;
        sStamp = std::to_string(h);

        ReadConversions();
        LOG_INFO("module", "mod-forever-journal: Compendium: {} items, {} of them never released, {} ways between them, {} conversions by use, and {} filled slots", sItems.size(), unreleased, ways.size(), sConversions.size(), Slots::Purge(sStore));
    }

    void HandleItems(Player* player, std::string const& req)
    {
        Send(player, "CMPIR:" + req + ":" + std::to_string(sRows.size()) + ":" + sStamp);
        if (!sRows.empty())
            SendRows(player, "CMPID:" + req, sRows);
        Send(player, "CMPIE:" + req);
    }

    void HandleSlots(Player* player, std::string const& req)
    {
        std::vector<std::string> rows;
        for (auto const& [item, k] : Slots::Filled(sStore, player->GetSession()->GetAccountId()))
            if (HasSlot(item))
                rows.push_back("F," + std::to_string(item) + "," + std::to_string(k.depositor) + "," + Escape(k.name, 24) + "," + std::to_string(k.at));
        std::set<uint32>& shown = sShown[player->GetGUID().GetCounter()];
        shown.clear();
        for (auto const& [item, place] : Slots::Missing(player, sStore))
        {
            shown.insert(item);
            rows.push_back("H," + std::to_string(item) + "," + std::to_string(player->GetItemCount(item, true)) + "," + (Player::IsBankPos(place.bag, place.slot) ? "K" : "B"));
        }
        Send(player, "CMPLR:" + req + ":" + std::to_string(rows.size()) + ":" + sStamp);
        if (!rows.empty())
            SendRows(player, "CMPLD:" + req, rows);
        Send(player, "CMPLE:" + req);
    }

    void HandleHolders(Player* player, std::string const& req)
    {
        Account::Load(player, { { Account::KIND_HELD, sItems } }, [req](Player* viewer, Account::Snapshot const& snap)
        {
            if (!viewer)
                return;
            std::map<uint32, Slots::Kept> const filled = Slots::Filled(sStore, viewer->GetSession()->GetAccountId());
            std::vector<std::string> rows;
            for (uint32 item : sItems)
            {
                std::vector<Account::Done> const* who = filled.count(item) ? nullptr : snap.Who(Account::KIND_HELD, item);
                if (!who)
                    continue;
                for (Account::Done const& d : *who)
                    if (Account::Character const* ch = d.guid != snap.viewer ? snap.Find(d.guid) : nullptr)
                    {
                        rows.push_back("H," + std::to_string(item) + "," + Escape(ch->name, 24));
                        break;
                    }
            }
            Send(viewer, "CMPHR:" + req + ":" + std::to_string(rows.size()));
            if (!rows.empty())
                SendRows(viewer, "CMPHD:" + req, rows);
            Send(viewer, "CMPHE:" + req);
        });
    }

    void HandlePutIn(Player* player, std::string_view command, std::string const& req, uint32 item)
    {
        if (!HasSlot(item))
            Slots::Reply(player, command, req, false, "That item has no slot in the Compendium.");
        else if (Slots::Filled(sStore, player->GetSession()->GetAccountId()).count(item))
            Slots::Reply(player, command, req, false, "Its slot already holds one.");
        else if (Slots::PutIn(player, sStore, { item }).empty())
            Slots::Reply(player, command, req, false, "You don't have one that can be put in right now.");
        else
            Slots::Reply(player, command, req, true, "");
    }

    void HandlePutAll(Player* player, std::string_view command, std::string const& req, uint32 page, bool spares)
    {
        std::vector<uint32> items;
        for (uint32 item : sShown[player->GetGUID().GetCounter()])
            if (auto const itr = sPages.find(item); itr != sPages.end() && (!page || (page >= BAND_PAGE ? itr->second.band == page - BAND_PAGE : itr->second.page == page)) && (!spares || player->GetItemCount(item, true) > 1))
                items.push_back(item);
        std::size_t const done = items.empty() ? 0 : Slots::PutIn(player, sStore, items).size();
        Slots::Reply(player, command, req, done != 0, done ? std::to_string(done) : "Nothing to put in.");
    }

    void HandleSources(Player* player, std::string const& req, uint32 item)
    {
        std::vector<std::string> rows;
        if (auto const itr = sDisenchanted.find(item); itr != sDisenchanted.end())
            for (auto const& [quality, levels] : itr->second)
                rows.push_back("D," + std::to_string(quality) + "," + std::to_string(levels.first) + "," + std::to_string(levels.second));
        Send(player, "CMPSR:" + req + ":" + std::to_string(rows.size()));
        if (!rows.empty())
            SendRows(player, "CMPSD:" + req, rows);
        Send(player, "CMPSE:" + req);
    }

    void HandleUses(Player* player, std::string const& req, uint32 item)
    {
        auto const itr = sUses.find(item);
        if (itr == sUses.end())
        {
            Send(player, "CMPUR:" + req + ":0");
            Send(player, "CMPUE:" + req);
            return;
        }
        std::vector<uint32> spells;
        for (Use const& u : itr->second)
            spells.push_back(u.spell);
        Account::Load(player, { { Account::KIND_SPELL, spells } }, [req, item](Player* viewer, Account::Snapshot const& snap)
        {
            if (!viewer)
                return;
            std::vector<std::string> rows;
            for (Use const& u : sUses.at(item))
            {
                std::vector<std::string> names;
                if (std::vector<Account::Done> const* who = snap.Who(Account::KIND_SPELL, u.spell))
                    for (Account::Done const& d : *who)
                        if (Account::Character const* ch = names.size() < MAX_KNOWN_NAMES ? snap.Find(d.guid) : nullptr)
                            names.push_back(Escape(ch->name, 24));
                rows.push_back("U," + std::to_string(u.skill) + "," + std::to_string(u.spell) + "," + std::to_string(u.made) + "," + std::to_string(u.count) + "," + std::to_string(u.learnAt) + "," + (names.empty() ? "-" : Join(names)));
            }
            Send(viewer, "CMPUR:" + req + ":" + std::to_string(rows.size()));
            SendRows(viewer, "CMPUD:" + req, rows);
            Send(viewer, "CMPUE:" + req);
        });
    }

    void HandleCompendium(Player* player, std::string_view command, std::string const& req, std::vector<std::string_view> const& args)
    {
        uint32 id = 0, spares = 0;
        if (command == "CMPI")
            HandleItems(player, req);
        else if (command == "CMPL")
            HandleSlots(player, req);
        else if (command == "CMPH")
            HandleHolders(player, req);
        else if (args.size() < 3 || !ParseUInt(args[2], id))
            SendError(player, req, "bad");
        else if (command == "CMPP")
            HandlePutIn(player, command, req, id);
        else if (command == "CMPA" && args.size() > 3 && ParseUInt(args[3], spares))
            HandlePutAll(player, command, req, id, spares != 0);
        else if (command == "CMPW")
            Slots::TakeOut(player, sStore, command, req, id);
        else if (command == "CMPS")
            HandleSources(player, req, id);
        else if (command == "CMPU")
            HandleUses(player, req, id);
        else
            SendError(player, req, "unknown");
    }

    class JournalTofuCompendiumWorld : public WorldScript
    {
    public:
        JournalTofuCompendiumWorld() : WorldScript("JournalTofuCompendiumWorld", { WORLDHOOK_ON_STARTUP }) { }

        // After the Journal's own, which runs the source lookup, and the Professions tab's, which reads the recipes: both register first.
        void OnStartup() override
        {
            if (GetConfig().enabled)
                Build();
        }
    };
}

std::vector<Journal::Compendium::Conversion> const& Journal::Compendium::Conversions() { return sConversions; }

// Called by AddJournalTofuProfessions (JournalTofuProfessions.h).
void AddJournalTofuCompendium()
{
    // Every item that could have a slot gets its sources looked up with the collections'.
    Journal::Sources::AddProvider([](std::vector<uint32>& items, std::vector<uint32>& /*spells*/)
    {
        for (auto const& [id, item] : *sObjectMgr->GetItemTemplateStore())
            if (MaterialOf(item).page != NO_PAGE)
                items.push_back(id);
    });
    Journal::RegisterCommand("CMP", HandleCompendium, 2.0f);
    new JournalTofuCompendiumWorld();
}
