/*
 * mod-forever-journal, Tofu Worldview fork: which page of the Journal a creature has (JournalTofuTargets.h).
 *
 * What gives an item is worked out at startup, the rest on the first call, and all of it is kept: spawns, kill credit, and loot change only with the database. World thread only.
 *
 * Released under the MIT License.
 */

#include "JournalTofuTargets.h"
#include "Creature.h"
#include "DatabaseEnv.h"
#include "GameObject.h"
#include "Journal.h"
#include "JournalTofuVendorGoods.h"
#include "JournalTofuWorld.h"
#include "Log.h"
#include "ObjectMgr.h"
#include "QueryResult.h"
#include "QuestDef.h"
#include "ScriptMgr.h"
#include "StringFormat.h"
#include "Timer.h"
#include <unordered_map>
#include <unordered_set>
#include <vector>

namespace
{
    using namespace Journal;
    using Journal::Targets::Page;

    // Enough of a creature's spawns, spread over all of them, to tell whether it lives in one instance.
    constexpr std::size_t SPAWNS_READ = 25;

    Page InJournal(Index::Place const& place)
    {
        Page page;
        page.instance = place.instance;
        page.boss = place.boss;
        page.variant = place.label.empty() || place.variant == 255 ? 0 : place.variant;
        return page;
    }

    Page BossPage(uint32 entry)
    {
        Index::Place place;
        if (Index::FindBossOf(entry, place))
            return InJournal(place);
        Page page;
        page.world = Bounty::WorldBossOf(entry);
        return page;
    }

    // The creatures whose kill counts as this one's (creature_template.KillCredit1 and 2).
    std::vector<uint32> const& CreditedBy(uint32 entry)
    {
        static std::unordered_map<uint32, std::vector<uint32>> const all = []
        {
            std::unordered_map<uint32, std::vector<uint32>> out;
            for (auto const& [id, t] : *sObjectMgr->GetCreatureTemplates())
                for (uint32 credit : t.KillCredit)
                    if (credit && credit != id)
                        out[credit].push_back(id);
            return out;
        }();
        static std::vector<uint32> const none;
        auto itr = all.find(entry);
        return itr == all.end() ? none : itr->second;
    }

    struct Giver
    {
        Page page;
        std::string name;
        bool alone = true;
        // The one boss that always drops it, whatever else may drop it now and then (the Head of Arugal, Ramstein's Frayed Abomination Stitching).
        Page sure;
        std::string sureName;
        bool oneBoss = true;
        Page boss;

        void Add(Page const& other, std::string const& otherName, float chance)
        {
            if (other.boss || other.world)
            {
                if (boss && !(boss == other))
                    oneBoss = false;
                boss = other;
                if (chance >= 100.0f)
                {
                    if (sure && sure.variant != other.variant)
                        sure.variant = 0;
                    else if (!sure)
                        sure = other;
                    sureName = otherName;
                }
            }
            if (!other || (page && !(page == other)))
                alone = false;
            else if (!page)
            {
                page = other;
                name = otherName;
            }
            else if (page.variant != other.variant)
                page.variant = 0;
        }
    };

    std::unordered_map<uint32, Giver> ReadGivers()
    {
        std::unordered_map<uint32, Giver> out;
        std::unordered_set<uint32> items;
        for (auto const& [id, quest] : sObjectMgr->GetQuestTemplates())
            for (uint32 item : quest->RequiredItemId)
                if (item)
                    items.insert(item);

        // Journal::Loot has the tables of every creature that drops one of them.
        for (auto const& [entry, t] : *sObjectMgr->GetCreatureTemplates())
            if (t.lootid)
                for (Journal::Loot::Drop const& d : Journal::Loot::For(Journal::Loot::Store::Creature, t.lootid))
                    if (items.count(d.item))
                        out[d.item].Add(BossPage(entry), t.Name, d.chance);

        // Of the objects it has the bosses' chests; any other object that holds one of them comes from the table itself.
        std::unordered_set<uint32> chests;
        for (auto const& [entry, t] : *sObjectMgr->GetGameObjectTemplates())
            if (uint32 const loot = t.GetLootId())
                for (Journal::Loot::Drop const& d : Journal::Loot::For(Journal::Loot::Store::GameObject, loot))
                    if (items.count(d.item))
                    {
                        chests.insert(loot);
                        Index::Place place;
                        out[d.item].Add(Index::FindBossOfChest(entry, place) ? InJournal(place) : Page(), t.name, d.chance);
                    }

        auto others = [&](char const* table, char const* column, char const* key)
        {
            if (QueryResult result = WorldDatabase.Query("SELECT CAST(`{}` AS UNSIGNED), CAST(`{}` AS SIGNED) FROM `{}`", key, column, table))
                do
                {
                    Field* f = result->Fetch();
                    int64 const item = f[1].Get<int64>();
                    if (item > 0 && items.count(uint32(item)) && !chests.count(uint32(f[0].Get<uint64>())))
                        out[uint32(item)].alone = out[uint32(item)].oneBoss = false;
                }
                while (result->NextRow());
        };
        others("gameobject_loot_template", "Item", "Entry");
        chests.clear();
        others("item_loot_template", "Item", "Entry");
        others("pickpocketing_loot_template", "Item", "Entry");
        others("skinning_loot_template", "Item", "Entry");
        others("fishing_loot_template", "Item", "Entry");
        others("npc_vendor", "item", "entry");
        for (auto& [item, giver] : out)
            if (!giver.alone && giver.oneBoss && giver.sure)
            {
                giver.page = giver.sure;
                giver.name = giver.sureName;
                giver.alone = true;
            }
        return out;
    }

    std::unordered_map<uint32, Giver> const& Givers()
    {
        static std::unordered_map<uint32, Giver> const all = ReadGivers();
        return all;
    }

    class JournalTofuTargetsWorld : public WorldScript
    {
    public:
        JournalTofuTargetsWorld() : WorldScript("JournalTofuTargetsWorld", { WORLDHOOK_ON_STARTUP }) { }

        void OnStartup() override
        {
            if (!GetConfig().enabled)
                return;
            uint32 const start = getMSTime();
            std::size_t alone = 0;
            for (auto const& [item, giver] : Givers())
                alone += giver.alone ? 1 : 0;
            LOG_INFO("module", ">> mod-forever-journal: {} quest items that one boss alone gives, in {} ms", alone, GetMSTimeDiffToNow(start));
        }
    };
}

void AddJournalTofuTargets()
{
    new JournalTofuTargetsWorld();
}

namespace Journal::Targets
{
    Page OfCreature(uint32 entry)
    {
        static std::unordered_map<uint32, Page> known;
        auto const [itr, added] = known.try_emplace(entry);
        Page& page = itr->second;
        if (!added || !entry)
            return page;
        if ((page = BossPage(entry)))
            return page;

        std::vector<Vendors::Spot> const spots = Vendors::SomeSpotsOf(entry, SPAWNS_READ);
        for (Vendors::Spot const& s : spots)
            if (s.map != spots.front().map)
                return page;
        Index::Place place;
        bool const inside = !spots.empty() && Index::FindInstanceOnMap(spots.front().map, place);
        if (!spots.empty() && !inside)
            return page;

        // A creature that stands for others: their one boss.
        Page credit;
        for (uint32 other : CreditedBy(entry))
        {
            Page const boss = BossPage(other);
            if (!boss || (credit && !(credit == boss)))
            {
                credit = Page();
                break;
            }
            if (!credit)
                credit = boss;
            else if (credit.variant != boss.variant)
                credit.variant = 0;
        }
        if (credit)
            page = credit;
        else if (inside)
            page.instance = place.instance;
        return page;
    }

    Page OfItem(uint32 item, std::string& name)
    {
        auto itr = Givers().find(item);
        if (itr == Givers().end() || !itr->second.alone)
            return Page();
        name = itr->second.name;
        return itr->second.page;
    }

    std::string Fields(Page const& page)
    {
        return Acore::StringFormat("{},{},{},{}", page.instance, page.boss ? *page.boss + 1 : 0, uint32(page.variant), page.world);
    }
}
