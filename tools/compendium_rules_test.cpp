// The Compendium's rules (src/JournalTofuCompendiumRules.h) on data exported from the world database: prints every page as the addon lays it out, and checks a few rows. Build and run: g++ -std=gnu++20 -Isrc -o /tmp/crt tools/compendium_rules_test.cpp && /tmp/crt <folder> [print|rows]
// <folder> holds five tab-separated files: items.tsv (id, name, class, subclass, item level, quality, gem properties, required level, inventory type; only items something gives), unreleased.tsv (the same for NEVER_RELEASED), ways.tsv (via, skill, item made, how many, <item>*<count> joined by /), loots.tsv (M or P, item milled or prospected, results joined by /), and reagents.tsv (every item a recipe somebody can learn takes: id, 1 when a vendor sells it, <skill>*<recipes> joined by /). Expected last line: compendium rules test OK.
#include "JournalTofuCompendiumRules.h"
#include <cstdio>
#include <fstream>
#include <iostream>
#include <sstream>
#include <tuple>

using namespace Journal::Compendium;

static std::vector<std::string> Split(std::string const& text, char by)
{
    std::vector<std::string> out;
    std::stringstream stream(text);
    for (std::string part; std::getline(stream, part, by);)
        out.push_back(part);
    return out;
}

int main(int argc, char** argv)
{
    if (argc < 2)
        return 2;
    std::string const folder = argv[1];
    std::vector<Material> all;
    std::set<std::uint32_t> in;
    std::map<std::uint32_t, Product> products;
    std::string line;
    std::map<std::uint32_t, std::pair<bool, std::uint32_t>> reagents;   // sold, and the skill with the most recipes
    std::set<std::uint32_t> crafted;
    for (std::ifstream f(folder + "/ways.tsv"); std::getline(f, line);)
        if (auto const v = Split(line, '\t'); v[0] != "U")
            crafted.insert(std::stoul(v[2]));
    for (std::ifstream f(folder + "/reagents.tsv"); std::getline(f, line);)
    {
        auto const v = Split(line, '\t');
        std::uint32_t skill = 0, most = 0;
        for (std::string const& use : Split(v[2], '/'))
            if (std::uint32_t const n = std::stoul(use.substr(use.find('*') + 1)); n > most)
            {
                skill = std::stoul(use);
                most = n;
            }
        reagents[std::stoul(v[0])] = { v[1] == "1", skill };
    }
    std::vector<Material> gearReagents;
    for (char const* file : { "/items.tsv", "/unreleased.tsv" })
    for (std::ifstream f(folder + file); std::getline(f, line);)
    {
        auto const v = Split(line, '\t');
        Material m{ std::uint32_t(std::stoul(v[0])), v[1], std::uint32_t(std::stoul(v[2])), std::uint32_t(std::stoul(v[3])), std::uint32_t(std::stoul(v[4])), std::uint32_t(std::stoul(v[5])), std::uint32_t(std::stoul(v[6])) };
        products[m.id] = { m.itemClass == 2 || m.itemClass == 4, std::uint32_t(std::stoul(v[7])) };
        m.worn = v.size() > 8 && v[8] != "0";
        if (auto const itr = reagents.find(m.id); itr != reagents.end())
        {
            m.usedBy = itr->second.second;
            m.sold = itr->second.first && !crafted.count(m.id);
        }
        std::tie(m.page, m.group) = PageOf(m);
        if (m.page == NO_PAGE)
        {
            if (m.usedBy)
                gearReagents.push_back(m);
            continue;
        }
        m.expansion = file[1] == 'u' ? UNRELEASED : ExpansionOf(m);
        in.insert(m.id);
        all.push_back(m);
    }
    std::vector<Way> ways, allWays;
    for (std::ifstream f(folder + "/ways.tsv"); std::getline(f, line);)
    {
        auto const v = Split(line, '\t');
        Way w;
        w.via = Via(v[0][0]);
        w.skill = std::stoul(v[1]);
        w.out = std::stoul(v[2]);
        w.count = std::stoul(v[3]);
        bool whole = in.count(w.out);
        if (v.size() > 4)
            for (std::string const& r : Split(v[4], '/'))
            {
                w.in.emplace_back(std::stoul(r), std::stoul(r.substr(r.find('*') + 1)));
                whole = whole && in.count(w.in.back().first);
            }
        if (!w.in.empty())
            allWays.push_back(w);
        if (whole && !w.in.empty())
            ways.push_back(w);
    }
    std::vector<Yield> loots;
    for (std::ifstream f(folder + "/loots.tsv"); std::getline(f, line);)
    {
        auto const v = Split(line, '\t');
        Yield l{ Via(v[0][0]), std::uint32_t(std::stoul(v[1])), {} };
        for (std::string const& r : Split(v[2], '/'))
            l.out.push_back(std::stoul(r));
        loots.push_back(l);
    }
    Arrange(all, ways, loots);
    SetLevels(all, allWays, products);

    std::map<std::uint32_t, Material const*> byId;
    std::map<int, int> count;
    std::map<std::uint32_t, std::pair<Page, Group>> places;
    for (Material const& m : all)
    {
        byId[m.id] = &m;
        ++count[m.page];
        places[m.id] = { m.page, m.group };
    }
    // rows: the CMPI answer without eras and uses, for looking at the layout with tools/compendium_test.lua (its global COMPENDIUM_ROWS).
    if (argc > 2 && std::string(argv[2]) == "rows")
    {
        for (Material const& m : all)
            printf("I,%u,%d,%d,%d,%u,0,1,%u,%u,%u,%u,%d,%s\n", m.id, m.page, m.expansion, m.group, m.quality, m.parent, m.set, m.low, m.high, m.band, m.name.c_str());
        for (Way const& w : ways)
        {
            printf("W,%c,%u,%u,%u,", w.via, w.skill, w.out, w.count);
            for (std::size_t i = 0; i < w.in.size(); ++i)
                printf("%s%u*%u", i ? "/" : "", w.in[i].first, w.in[i].second);
            printf(",%u,", w.via == COMBINE ? 0 : 900000 + w.out);     // no recipe ids here: a made-up one
            std::vector<std::uint32_t> const turns = TurnsInto(w, places);
            for (std::size_t i = 0; i < turns.size(); ++i)
                printf("%s%u", i ? "/" : "", turns[i]);
            printf(turns.empty() ? "-\n" : "\n");
        }
        for (Yield const& l : loots)
        {
            std::string out;
            for (std::uint32_t id : l.out)
                if (in.count(id))
                    out += (out.empty() ? "" : "/") + std::to_string(id);
            if (in.count(l.in) && !out.empty())
                printf("L,%c,%u,%s\n", l.via, l.in, out.c_str());
        }
        return 0;
    }
    if (argc > 2)
        for (Material const& m : all)
        {
            std::string row;
            for (Material const* up = &m; up; up = up->parent ? byId[up->parent] : nullptr)
                row = (up->parent ? " > " : "") + up->name + row;
            printf("%d.%d.%d set %u band %d (%u-%u)\t%s\n", m.page, m.expansion, m.group, m.set, m.band, m.low, m.high, row.c_str());
        }
    int errors = 0;
    auto check = [&](std::uint32_t id, std::uint32_t parent)
    {
        if (!byId.count(id) || byId[id]->parent != parent)
        {
            printf("wrong: %u stands behind %u, not %u\n", id, byId.count(id) ? byId[id]->parent : 0, parent);
            ++errors;
        }
    };
    check(2841, 3576);      // Bronze Bar behind Tin Bar
    check(3859, 3575);      // Steel Bar behind Iron Bar
    check(3577, 2776);      // Gold Bar behind Gold Ore, not Iron Bar
    check(17771, 18562);    // Elementium Bar behind its ore
    check(12360, 12359);    // Arcanite Bar behind Thorium Bar
    check(35128, 23449);    // Hardened Khorium behind Khorium Bar
    check(7078, 0);         // Essence of Fire: transmutes run in circles
    check(22452, 22573);    // Primal Earth behind its mote
    check(22573, 0);
    check(35624, 37701);    // Eternal Earth behind Crystallized Earth
    check(22461, 25843);    // Runed Fel Iron Rod behind the plain one
    check(36919, 36918);    // Cardinal Ruby behind Scarlet Ruby
    auto level = [&](std::uint32_t id, Band band)
    {
        if (!byId.count(id) || byId[id]->band != band)
        {
            printf("wrong: %u is in band %d, not %d\n", id, byId.count(id) ? byId[id]->band : -1, band);
            ++errors;
        }
    };
    auto turns = [&](std::uint32_t out, std::vector<std::uint32_t> const& wanted)
    {
        for (Way const& w : ways)
            if (w.out == out && TurnsInto(w, places) != wanted)
            {
                printf("wrong: what turns into %u\n", out);
                ++errors;
            }
    };
    turns(2840, { 2770 });              // Copper Bar
    turns(2841, { 2840, 3576 });        // Bronze Bar: both
    turns(3859, { 3575 });              // Steel Bar: not the coal
    turns(17771, { 18562 });            // Elementium Bar: only its ore
    turns(37663, { 41163 });            // Titansteel Bar
    turns(12655, { 12359 });            // Enchanted Thorium Bar, by both professions
    turns(4236, { 4235 });              // Cured Heavy Hide: not the salt
    turns(24271, { 21842 });            // Spellcloth
    turns(21844, { 21840 });            // Bolt of Soulcloth
    turns(36919, { 36918 });            // Cardinal Ruby: not the fire
    turns(12360, { 12359 });            // Arcanite Bar
    turns(12644, { 12365 });            // Dense Grinding Stone
    turns(43126, { 39343 });            // Ink of the Sea
    turns(6371, { 6359 });              // Fire Oil
    for (std::uint32_t none : { 9210u, 43145u, 11128u, 11130u, 4359u, 4357u, 20816u, 7071u })
        turns(none, {});                // Ghost Dye, a vellum, both rods, bolts, powder, wire, and a buckle
    level(2770, LEVELS_1);      // Copper Ore, by its bar's gear
    level(2841, LEVELS_11);     // Bronze Bar
    level(3575, LEVELS_21);     // Iron Bar
    level(3859, LEVELS_31);     // Steel Bar: its row breaks
    level(10620, LEVELS_51);    // Thorium Ore, though its item level is 40
    level(2592, LEVELS_11);     // Wool Cloth
    level(10998, LEVELS_11);    // Lesser and Greater Astral Essence, side by side
    level(11082, LEVELS_11);
    level(23424, LEVELS_58);
    level(36912, LEVELS_68);
    for (Material const& m : all)
        if (m.page == HERBS && m.set && byId.count(m.set) && m.band != byId[m.set]->band)
        {
            printf("wrong: %s is not in its pigment's band\n", m.name.c_str());
            ++errors;
        }
    auto group = [&](std::uint32_t id, Group wanted)
    {
        if (!byId.count(id) || byId[id]->group != wanted)
        {
            printf("wrong: %u is in section %d, not %d\n", id, byId.count(id) ? byId[id]->group : -1, wanted);
            ++errors;
        }
    };
    group(769, NO_GROUP);       // Chunk of Boar Meat
    group(6889, EGGS);          // Small Egg
    group(2678, SPICES);        // Mild Spices
    group(6358, OILS);          // Oily Blackmouth and its oil
    group(6370, OILS);
    group(6289, NO_GROUP);      // Raw Longjaw Mud Snapper
    group(13468, UNMILLED);     // Black Lotus
    group(765, NO_GROUP);       // Silverleaf
    group(10285, SILK);         // Shadow Silk
    group(4306, NO_GROUP);      // Silk Cloth
    group(4291, THREADS);       // Silken Thread
    group(4289, SALTS);         // Salt, beside the hides it cures
    group(4231, HIDES);
    group(6218, RODS);          // Runed Copper Rod
    group(6219, ENGINEERING_TOOLS);     // Arclight Spanner, a weapon by its class
    group(10498, ENGINEERING_TOOLS);
    group(9149, OTHER_TOOLS);   // Philosopher's Stone, a trinket by its class
    for (std::uint32_t tool : { 6218u, 6217u, 6219u, 10498u, 40772u, 40892u, 40893u, 2901u, 7005u, 5956u, 9149u, 15846u, 4471u, 20815u, 20824u, 39505u })
        if (!byId.count(tool) || byId[tool]->page != TOOLS)
        {
            printf("wrong: %u isn't on Profession Tools\n", tool);
            ++errors;
        }
    // Everything a recipe takes has a slot, but what is worn.
    for (Material const& m : gearReagents)
        if (m.itemClass != 2 && m.itemClass != 4 && !m.worn)
        {
            printf("wrong: the reagent %u %s has no slot\n", m.id, m.name.c_str());
            ++errors;
        }
    auto stands = [&](std::uint32_t id, Page page, Group wanted)
    {
        if (!byId.count(id) || byId[id]->page != page || byId[id]->group != wanted)
        {
            printf("wrong: %u isn't on page %d, section %d\n", id, page, wanted);
            ++errors;
        }
    };
    for (std::uint32_t rune : { 12662u, 20520u, 22682u })
        stands(rune, SUPPLIES, RUNES);
    stands(6260, CLOTH, DYES);          // Blue Dye, as before
    stands(159, MEAT, DRINKS);          // Refreshing Spring Water, bought
    stands(17034, ENCHANTING, BOUGHT);  // Maple Seed, bought
    stands(6149, SUPPLIES, POTIONS);    // Greater Mana Potion, though a vendor has a few
    stands(5373, SUPPLIES, NO_GROUP);   // Lucky Charm
    for (std::uint32_t none : { 27503u, 3824u, 118u, 30816u })
        turns(none, {});                // a scroll, an oil, a potion, and bread are no conversion of what goes into them
    // One that HAND doesn't name.
    Material fresh;
    fresh.id = 999999;
    fresh.name = "New Thing";
    fresh.usedBy = 197;
    fresh.itemClass = 15;
    for (auto const& [sold, page] : { std::pair{ true, CLOTH }, std::pair{ false, SUPPLIES } })
        if (fresh.sold = sold; PageOf(fresh).first != page)
        {
            printf("wrong: where a new reagent goes\n");
            ++errors;
        }
    fresh.worn = true;
    if (PageOf(fresh).first != NO_PAGE)
        ++errors;
    for (Material const& m : all)
        if (m.parent && byId[m.parent]->group != m.group)
        {
            printf("wrong: %s's row goes into another section\n", m.name.c_str());
            ++errors;
        }
    level(40248, LEVELS_68);    // Eternal Might, never released: by its item level
    for (Unreleased const& u : NEVER_RELEASED)
        if (!byId.count(u.id) || byId[u.id]->expansion != UNRELEASED || byId[u.id]->page != u.page || byId[u.id]->low || byId[u.id]->parent || byId[u.id]->set)
        {
            printf("wrong: %u isn't on its page as never released\n", u.id);
            ++errors;
        }
    for (Material const& m : all)
        if (m.parent == m.id)
            ++errors;
    for (auto const& [page, n] : count)
        printf("page %d: %d\n", page, n);
    printf("%zu items, %zu ways\n", all.size(), ways.size());
    printf(errors ? "%d errors\n" : "compendium rules test OK\n", errors);
    return errors != 0;
}
