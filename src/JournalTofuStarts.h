/*
 * Tofu Worldview fork: who starts the game with an item, in words, for the source "You start with it" (JournalCollections.cpp, BuildStarts). Pure text, tested by tools/starts_test.cpp.
 *
 * Released under the MIT License.
 */

#ifndef MOD_FOREVER_JOURNAL_TOFU_STARTS_H
#define MOD_FOREVER_JOURNAL_TOFU_STARTS_H

#include <array>
#include <cstdint>
#include <set>
#include <string>
#include <utility>
#include <vector>

namespace Journal::Starts
{
    using Kind = std::pair<uint8_t, uint8_t>; // race, class
    using Kinds = std::set<Kind>;

    constexpr uint8_t DEATH_KNIGHT = 6;
    constexpr std::array<char const*, 12> RACES = { "", "Human", "Orc", "Dwarf", "Night Elf", "Undead", "Tauren", "Gnome", "Troll", "", "Blood Elf", "Draenei" };
    constexpr std::array<char const*, 12> CLASSES = { "", "Warrior", "Paladin", "Hunter", "Rogue", "Priest", "Death Knight", "Shaman", "Mage", "Warlock", "", "Druid" };

    inline std::string Join(std::vector<std::string> const& names)
    {
        std::string out;
        for (std::size_t i = 0; i < names.size(); ++i)
            out += (i == 0 ? "" : i + 1 < names.size() ? ", " : names.size() > 2 ? ", or " : " or ") + names[i];
        return out;
    }

    template <std::size_t N>
    std::vector<std::string> NamesOf(std::set<uint8_t> const& ids, std::array<char const*, N> const& names)
    {
        std::vector<std::string> out;
        for (uint8_t id : ids)
            out.push_back(id < N && *names[id] ? names[id] : "other");
        return out;
    }

    // some: the races and classes that get it; all: every race and class a character can be.
    inline std::string Who(Kinds const& some, Kinds const& all)
    {
        std::set<uint8_t> races, classes;
        for (auto const& [race, cls] : some)
        {
            races.insert(race);
            classes.insert(cls);
        }
        // Whether the item goes to exactly those of all that pass.
        auto exactly = [&](auto&& passes)
        {
            Kinds out;
            for (Kind const& k : all)
                if (passes(k.first, k.second))
                    out.insert(k);
            return out == some;
        };
        auto raceIn = [&](uint8_t race) { return races.count(race) != 0; };
        auto classIn = [&](uint8_t cls) { return classes.count(cls) != 0; };

        std::string raceText = races == std::set<uint8_t>{ 1, 3, 4, 7, 11 } ? "Alliance character" : races == std::set<uint8_t>{ 2, 5, 6, 8, 10 } ? "Horde character" : Join(NamesOf(races, RACES));
        std::string const classText = Join(NamesOf(classes, CLASSES));
        if (some == all)
            return "every new character";
        if (exactly([](uint8_t, uint8_t cls) { return cls != DEATH_KNIGHT; }))
            return "every new character but Death Knights";
        if (exactly([&](uint8_t race, uint8_t) { return raceIn(race); }))
            return "every new " + raceText;
        if (exactly([&](uint8_t race, uint8_t cls) { return raceIn(race) && cls != DEATH_KNIGHT; }))
            return "every new " + raceText + " but Death Knights";
        if (exactly([&](uint8_t, uint8_t cls) { return classIn(cls); }))
            return "every new " + classText;
        if (races.size() == 1 && classes.size() <= 3 && exactly([&](uint8_t race, uint8_t cls) { return raceIn(race) && classIn(cls); }))
            return "every new " + raceText + " " + classText;
        if (classes.size() <= 3)
            return "some new characters: " + classText;
        if (races.size() <= 3)
            return "some new characters: " + raceText;
        return "some new characters";
    }
}

#endif
