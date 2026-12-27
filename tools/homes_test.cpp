// The theme a collected thing is listed under (src/JournalTofuHomes.h). Build and run: g++ -std=c++20 -Isrc tools/homes_test.cpp -o /tmp/homes_test && /tmp/homes_test. Expected: homes test OK.
// With a file name it reads rows "<page>\t<name>\t<theme>,<sub>,<chance>;..." instead and prints each with the theme picked, to read through real data.
#include "JournalTofuHomes.h"
#include <cstdio>
#include <fstream>
#include <iostream>
#include <sstream>
#include <string>

using namespace Journal::Homes;

static int errors = 0;
static void Check(char const* what, bool ok)
{
    if (!ok)
    {
        ++errors;
        std::printf("ERROR %s\n", what);
    }
}

static bool Is(char page, std::vector<Way> const& ways, uint32_t theme, uint32_t sub)
{
    Way const w = Pick(page, ways);
    return w.theme == theme && w.sub == sub;
}

int main(int argc, char** argv)
{
    if (argc > 1)
    {
        std::ifstream in(argv[1]);
        for (std::string line; std::getline(in, line);)
        {
            std::istringstream row(line);
            std::string page, name, list;
            std::getline(row, page, '\t');
            std::getline(row, name, '\t');
            std::getline(row, list, '\t');
            std::vector<Way> ways;
            std::istringstream parts(list);
            for (std::string part; std::getline(parts, part, ';');)
            {
                Way w;
                if (std::sscanf(part.c_str(), "%u,%u,%f", &w.theme, &w.sub, &w.chance) == 3)
                    ways.push_back(w);
            }
            Way const w = Pick(page[0], ways);
            std::cout << page << '\t' << w.theme << '\t' << w.sub << '\t' << name << '\t' << list << '\n';
        }
        return 0;
    }
    uint32_t const christmas = HolidayOf("Winter Veil");
    Check("a holiday's name", christmas && std::string_view(HOLIDAYS[christmas - 1].name) == "Winter Veil");
    Check("both fishing contests are one", HolidayOf("Kalu'ak Fishing Derby Turn-ins") == HolidayOf("Stranglethorn Fishing Extravaganza - The Crew") && HolidayOf("Kalu'ak Fishing Derby Turn-ins"));
    Check("a season of fish is no holiday", !HolidayOf("Summer seasonal fish") && !HolidayOf("Pyrewood Village") && !HolidayOf(""));
    Check("a holiday's achievements", HolidayOfCategory(156) == christmas && !HolidayOfCategory(0) && !HolidayOfCategory(14941));
    Check("Christmas over the box, the drop, and the auction house", Is('M', { { CONTAINER, 54218, 5 }, { EVENT, christmas, 1 }, { AUCTION, 0, 100 }, { DROP, CREATURES, 0.02f } }, EVENT, christmas));
    Check("not Christmas when a vendor sells it all year", Is('T', { { EVENT, christmas, 100 }, { VENDOR, OTHER_VENDORS, 100 } }, VENDOR, OTHER_VENDORS));
    Check("food at a holiday and at a baker", Is('K', { { EVENT, christmas, 100 }, { DROP, CREATURES, 5 } }, EVENT, christmas) && Is('K', { { EVENT, christmas, 100 }, { VENDOR, OTHER_VENDORS, 100 } }, VENDOR, OTHER_VENDORS));
    Check("honor over reputation", ThemeOfFaction(729) == PVP && Is('M', { { REPUTATION, 1077, 100 }, { PVP, BATTLEGROUNDS, 100 } }, PVP, BATTLEGROUNDS));
    Check("a city's mount over the quest that swaps an old one for it", Is('M', { { QUEST, SINGLE_QUESTS, 100 }, { VENDOR, CITY_MOUNTS, 100 } }, VENDOR, CITY_MOUNTS));
    Check("raiding's reputations", ThemeOfFaction(1156) == DROP && ThemeOfFaction(1015) == REPUTATION);
    Check("a raid's drop over a vendor", Is('T', { { VENDOR, OTHER_VENDORS, 100 }, { DROP, RAIDS, 16 } }, DROP, RAIDS));
    Check("a sliver of a chance in a raid is not its theme", Is('T', { { VENDOR, OTHER_VENDORS, 100 }, { DROP, RAIDS, 0.02f } }, VENDOR, OTHER_VENDORS));
    Check("the likelier box", Is('P', { { CONTAINER, 900090, 0.2f }, { CONTAINER, 900091, 0.4f } }, CONTAINER, 900091));
    Check("the auction house only when nothing else gives it", Is('P', { { AUCTION, 0, 100 }, { CONTAINER, 900090, 0.2f } }, CONTAINER, 900090) && Is('P', { { AUCTION, 0, 100 } }, AUCTION, 0));
    Check("nothing", Is('M', {}, NONE, 0));
    std::puts(errors ? "homes test FAILED" : "homes test OK");
    return errors != 0;
}
