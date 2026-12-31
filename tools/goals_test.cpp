// The ID table of the server's own achievements (src/JournalTofuGoals.h). Only the core's headers are needed. Run, with CORE the core's folder: g++ -std=c++20 -Wall -Wextra -Isrc -I$CORE/src/common -I$CORE/src/common/Utilities -I$CORE/src/server/shared -I$CORE/src/server/shared/DataStores tools/goals_test.cpp -o /tmp/goals_test && /tmp/goals_test
// With the generated tables as arguments (achievements.tsv, criteria.tsv: id, achievement, type, asset, quantity, description, flags, data, goal), it also checks every ID against them.
#include "JournalTofuDungeons.h"
#include "JournalTofuGoals.h"
#include "JournalTofuGoalsProfessions.h"
#include "JournalTofuGoalsQuests.h"
#include "JournalTofuPaths.h"
#include "JournalTofuWorldBossGoals.h"
#include <algorithm>
#include <cstdio>
#include <array>
#include <fstream>
#include <map>
#include <set>
#include <sstream>
#include <string>
#include <vector>

using namespace Journal::Goals;

static int failed = 0;
#define CHECK(x) do { if (!(x)) { std::printf("FAILED line %d: %s\n", __LINE__, #x); ++failed; } } while (0)

static_assert(Id(GOAL_HARDCORE, 1, TEAM_ALLIANCE) == 60100 && Id(GOAL_NORTHREND, ALL_CLASSES, TEAM_HORDE) == LAST_CLASS_GOAL);
static_assert(Id(GOAL_CLASSIC, DEATH_KNIGHT, TEAM_ALLIANCE) == 0 && Id(GOAL_CLASSIC, DEATH_KNIGHT, TEAM_HORDE) == 0);
static_assert(Id(GOAL_EXILED, 1, TEAM_ALLIANCE) == FIRST_EXILED && Id(GOAL_EXILED, ALL_CLASSES, TEAM_HORDE) == LAST_EXILED && CriterionOf(GOAL_EXILED, 1, TEAM_ALLIANCE) == FIRST_EXILED_CRITERION && ChallengeOf(GOAL_EXILED) == 60006);
static_assert(CriterionOf(GOAL_HARDCORE, 1, TEAM_ALLIANCE) == 60300 && FULL_RUN_ASSET == 16060656);

static_assert(IsWarSum(NINETEEN_WINS) && IsWarSum(SIEGE_ENGINEER_H) && IsWarSum(LOST_AND_FOUND) && !IsWarSum(FULL_FLAGG) && !IsWarSum(60322) && !IsWarSum(TEN_WIN) && !IsWarSum(ONE_SHOT));
static_assert(IsWarRecord(CLANKERS_DOZEN) && IsWarRecord(METHOD) && !IsWarRecord(BOUNTY_BOARD) && !IsWarRecord(60342) && IsWarRecord(60343) && IsWarRecord(60364) && IsWarRecord(EVERY_SQUAD) && IsWarRecord(BIGGER_NINETEEN) && !IsWarRecord(BIGGER_ONE));

using Row = std::vector<std::string>;

static std::vector<Row> Read(char const* path)
{
    std::vector<Row> rows;
    std::ifstream in(path);
    CHECK(in.good());
    std::string line;
    std::getline(in, line);
    while (std::getline(in, line))
    {
        Row row;
        std::istringstream fields(line);
        for (std::string field; std::getline(fields, field, '\t');)
            row.push_back(field);
        row.resize(14);
        rows.push_back(row);
    }
    return rows;
}

static void CheckTables(char const* achievements, char const* criteria)
{
    std::map<uint32, Row> ach;
    std::size_t dungeons = 0;
    for (Row const& r : Read(achievements))
    {
        uint32 const id = uint32(std::stoul(r[0]));
        if (id >= 62000 && id <= 62009) // mod-individual-progression gives them in code (its src/IndividualProgressionStages.h)
            continue;
        if (id == 61600 || id == 61601) // Grandfathered In: the core counts it, and the module has no table of it
            continue;
        if (Journal::Dungeons::Is(id))
        {
            CHECK(r[2] == "-");
            ++dungeons;
            continue;
        }
        ach[id] = r;
    }
    CHECK(dungeons > 0);
    std::set<uint32> ours;
    for (uint32 id = 60000; id <= 61599; ++id)
        if (IsPvp(id) || IsFishing(id) || IsSecond(id) || IsClassGoal(id) || IsFullRuns(id) || Journal::Island::Is(id) || Journal::ServiceGoals::Is(id) || IsMoreBounties(id) || Journal::ZoneQuests::Is(id) || Journal::ProfessionGoals::Is(id) || id == Journal::Paths::DRUID || id == Journal::Paths::ALL)
            ours.insert(id);
    CHECK(ours.size() == ach.size());
    for (uint32 id : ours)
        CHECK(ach.count(id));
    for (auto const& [id, r] : ach)
        if (Place const p = PlaceOf(id))
        {
            CHECK(r[2] == (p.team == TEAM_HORDE ? "H" : "A"));
            CHECK(r[3] == std::to_string(p.goal == GOAL_EXILED ? 15208 : p.goal <= GOAL_ALL_CHALLENGES ? 15201 + p.goal : 15207));
        }

    std::map<uint32, uint32> next;   // the next criterion of an all-classes achievement
    std::size_t seen = 0, credits = 0, finals = 0, worldBosses = 0;
    for (Row const& r : Read(criteria))
    {
        uint32 const id = uint32(std::stoul(r[0])), of = uint32(std::stoul(r[1])), type = uint32(std::stoul(r[2])), asset = uint32(std::stoul(r[3]));
        std::string const& goal = r[8];
        auto starts = [&goal](char const* text) { return goal.rfind(text, 0) == 0; };
        auto number = [&goal] { return uint32(std::stoul(goal.substr(goal.find(':') + 1))); };
        Place const p = PlaceOf(of);
        if (IsMadeUpAsset(asset))
            CHECK(asset == MadeUpAsset(id));
        ++seen;
        if (Journal::Dungeons::Is(of))
        {
            // A made-up creature needs its line in JournalTofuDungeons.h, or nothing ever counts it.
            bool const final = starts("DEATHLESS:") || starts("TIMED:");
            CHECK(IsMadeUpAsset(asset) == (final || starts("CREDIT:") || starts("WORLDBOSS:")) && (type == 8 || (type == 0 && r[7] == "0" && r[4] == "1")));
            if (final)
            {
                ++finals;
                bool known = false;
                for (Journal::Dungeons::Final const& f : Journal::Dungeons::FINALS)
                    known |= f.creature == number() && (starts("DEATHLESS:") ? f.deathless == id : f.timed == id && f.seconds == uint32(std::stoul(goal.substr(goal.rfind(':') + 1))));
                CHECK(known);
            }
            if (starts("WORLDBOSS:"))
            {
                Journal::WorldBossGoals::Boss const* b = Journal::WorldBossGoals::Find(number());
                CHECK(b && (of == Journal::WorldBossGoals::ALL ? b->all : b->set) == id);
                CHECK(of == Journal::WorldBossGoals::ALL || of == (number() == 17711 || number() == 18728 ? Journal::WorldBossGoals::OUTLAND : Journal::WorldBossGoals::AZEROTH));
                ++worldBosses;
            }
            if (!starts("CREDIT:"))
                continue;
            bool found = false;
            for (Journal::Dungeons::Encounter const& e : Journal::Dungeons::SCRIPTED)
                found |= e.criterion == id && e.creature == number();
            for (Journal::Dungeons::Encounter const& e : Journal::Dungeons::EITHER)
                found |= e.criterion == id && e.creature == number();
            CHECK(found);
            credits += found;
            continue;
        }
        if (goal == "ALLCLASS")
        {
            CHECK(p.IsAllClasses() && type == 8);
            auto [itr, added] = next.try_emplace(of, CriterionOf(p.goal, ALL_CLASSES, p.team));
            CHECK(itr->second++ == id);
            Place const part = PlaceOf(asset);
            CHECK(part.goal == p.goal && part.team == p.team && !part.IsAllClasses());
        }
        else if (starts("CLASS:"))
            CHECK(p.classId == number() && type == 8 && asset == ChallengeOf(p.goal) && id == CriterionOf(p.goal, p.classId, p.team));
        else if (starts("STAGE:"))
            CHECK(p.classId == std::stoul(goal.substr(goal.rfind(':') + 1)) && StageOf(p.goal) == number() && asset == MadeUpAsset(id) && id == CriterionOf(p.goal, p.classId, p.team));
        else if (starts("FULLRUNS:"))
        {
            // FULLRUNS:<ANY|A|H>:<class>; ANY fills from either faction.
            uint8 const cls = uint8(std::stoul(goal.substr(goal.rfind(':') + 1)));
            CHECK(IsFullRuns(of) && type == 0 && asset == MadeUpAsset(id) && (goal[9] == 'A' && goal[10] == 'N') == (of == FULL_RUNS_ANY));
            CHECK((goal[9] != 'H' && FullRunsCriterion(of, cls, TEAM_ALLIANCE) == id) || (goal[9] == 'H' && FullRunsCriterion(of, cls, TEAM_HORDE) == id));
            CHECK(of != FULL_RUNS_ANY || FullRunsCriterion(of, cls, TEAM_HORDE) == id);
        }
        else if (starts("PATH:"))
        {
            // PATH:<class>:<deed>, for that class only.
            uint32 const cls = number(), deed = uint32(std::stoul(goal.substr(goal.rfind(':') + 1)));
            CHECK(type == 0 && r[4] == "1" && r[7] == "21:" + std::to_string(cls) && of == Journal::Paths::Of(uint8(cls)) && id == Journal::Paths::Criterion(uint8(cls), uint8(deed)));
        }
        else if (starts("PATHS:"))
            CHECK(type == 0 && r[4] == "1" && r[7] == "0" && of == Journal::Paths::ALL && id == Journal::Paths::AllCriterion(uint8(number())));
        else if (goal == "FULLRUN")
            CHECK(id == FULL_RUN_CRITERION && of == FULL_RUN && asset == FULL_RUN_ASSET);
        else if (starts("VENDOR_LIST:"))
            CHECK(of == FULL_FLAGG && number() <= VENDOR_LISTS && id == FIRST_VENDOR_LIST_CRITERION + number() - 1);
        else if (starts("OBJECTIVE:"))
            CHECK((of == EVERY_BANNER_A || of == EVERY_BANNER_H) && id == ObjectiveCriterion(number(), of == EVERY_BANNER_H ? TEAM_HORDE : TEAM_ALLIANCE));
        else if (starts("FIGURE:"))
            CHECK((of == SIEGE_ENGINEER_A || of == SIEGE_ENGINEER_H) && id == FigureCriterion(number(), of == SIEGE_ENGINEER_H ? TEAM_HORDE : TEAM_ALLIANCE));
        else if (starts("BOUNTY:"))
        {
            bool found = false;
            for (BountyGoal const& b : BOUNTIES)
                found |= b.criterion == id && b.achievement == of && "MAE"[b.kind] == goal.back();
            CHECK(found);
        }
        else if (starts("ALL:"))
        {
            bool found = false;
            for (BountyGoal const& b : ALL_BOUNTIES)
                found |= b.criterion == id && b.achievement == of && "MAE"[b.kind] == goal.back();
            CHECK(found && IsEveryBounty(of) && std::stoul(r[4]) == 1);
        }
        else if (Journal::ZoneQuests::Is(of))
        {
            using namespace Journal::ZoneQuests;
            CHECK(ach[of][2] == (of % 2 ? "H" : "A"));
            if (IsEvery(of))
                CHECK(type == 0 && id == CriterionOfEvery(of) && asset == MadeUpAsset(id) && std::stoul(r[4]) == 1);
            else if (IsSome(of))
                CHECK(type == 11 && asset && std::stoul(r[4]) > 0);
            else
            {
                std::vector<uint32> const parts = PartsOf(of);
                uint32& n = next[of];
                CHECK(type == 8 && n < parts.size() && parts[n] == asset);
                ++n;
            }
        }
        else if (Journal::ProfessionGoals::Is(of))
        {
            using namespace Journal::ProfessionGoals;
            Journal::ProfessionGoals::Goal const& g = Of(of);
            uint32 const quantity = uint32(std::stoul(r[4])), n = id - Journal::ProfessionGoals::FIRST_FISH_CRITERION;
            CHECK(ach[of][2] == "-");
            if (g.what == Journal::ProfessionGoals::FISH)
                CHECK(type == 42 && n < FISH_COUNT && asset && next[of]++ == n);
            else if (g.what == FLYING)
                CHECK(type == 34 && asset == (of == COLD_WEATHER_FLYING ? 54197 : 900100) && id == Journal::ProfessionGoals::CriterionOf(of));
            else
                CHECK(goal == "PROF" && type == 0 && id == Journal::ProfessionGoals::CriterionOf(of) && asset == MadeUpAsset(id) && r[7] == "0" && quantity == (IsRecipes(g.what) ? 1 : g.count));
        }
        else if (of == Journal::Island::LICENSES)
        {
            uint32 const n = id - Journal::Island::FIRST_LICENSE_PART_CRITERION;
            CHECK(type == 8 && n < Journal::Island::LICENSE_COUNT && asset == Journal::Island::FIRST_LICENSE_BOUGHT + n);
        }
        else if (goal == "STAGE")
            CHECK(of >= 62000 && of <= 62009 && type == 0 && r[7] == "0" && id == of + 3000 && asset == MadeUpAsset(id));
        else if (goal == "SERVICE")
        {
            using namespace Journal::ServiceGoals;
            CHECK(Journal::ServiceGoals::Is(of) && type == 0 && r[7] == "0" && asset == MadeUpAsset(id) && (id == Journal::ServiceGoals::CriterionOf(of) || (of == CRUNCHING && id == STAT_PINNED_CRITERION)));
        }
        else if (goal == "ISLAND")
        {
            using namespace Journal::Island;
            uint32 const first = of == FOUR_TOMES ? FIRST_TOME_CRITERION : Journal::Island::CriterionOf(of);
            uint32 const count = of == FOUR_TOMES ? TOME_SKILL_COUNT : 1;
            CHECK(Is(of) && type == 0 && asset == MadeUpAsset(id) && id >= first && id < first + count);
        }
        else if (Journal::Island::Is(of))
            CHECK(type == 34 && id == Journal::Island::CriterionOf(of) && of - Journal::Island::FIRST_SPECIALTY < Journal::Island::SPECIALTY_COUNT && asset == Journal::Island::SPECIALTIES[of - Journal::Island::FIRST_SPECIALTY]);
        else if (goal == "ROBE")
            CHECK((of == STITCHED_FOR_OUTLAND_A || of == STITCHED_FOR_OUTLAND_H) && id == RobeCriterion(of == STITCHED_FOR_OUTLAND_H ? TEAM_HORDE : TEAM_ALLIANCE) && IsLevel19(of));
        else if (goal == "POLE")
            CHECK(id == POLE_CRITERION && of == GOT_AWAY && IsLevel19(of));
        else if (starts("BUY:"))
            CHECK((of == TEA_AND_TEMPER_A || of == TEA_AND_TEMPER_H) && id == BoughtCriterion(goal == "BUY:TEA", of == TEA_AND_TEMPER_H ? TEAM_HORDE : TEAM_ALLIANCE) && IsLevel19(of));
        else if (starts("SAME:"))
        {
            uint32 const n = id - FIRST_SAME_CRITERION;
            CHECK(n < SAME_STEPS * BOUNTY_KINDS && of == FIRST_SAME + n && "MAE"[n / SAME_STEPS] == goal.back());
        }
        else if (starts("SQUAD"))
        {
            uint32 const n = goal == "SQUADS" ? id - FIRST_SQUAD_CRITERION : goal == "SQUAD_EVERY" ? id - EVERY_SQUAD_CRITERION : id - FIRST_SAME_SQUAD_CRITERION;
            CHECK(IsMoreBounties(of) && asset == MadeUpAsset(id) && IsEveryBounty(of) == (goal == "SQUAD_EVERY") && (goal != "SQUAD_EVERY" || std::stoul(r[4]) == 1) && n < (goal == "SQUADS" ? SQUAD_STEPS : goal == "SQUAD_EVERY" ? 1 : SAME_STEPS) && of == (goal == "SQUADS" ? FIRST_SQUAD : goal == "SQUAD_EVERY" ? EVERY_SQUAD : FIRST_SAME_SQUAD) + n);
        }
        else if (goal == "HEALTH")
        {
            uint32 const step = id - FIRST_HEALTH_CRITERION;
            CHECK(step < HEALTH_STEP_COUNT && of == FIRST_HEALTH + step && std::stoul(r[4]) == HEALTH_STEPS[step] && IsLevel19(of));
        }
        else if (goal == "BIGGER" || goal == "ONESHOT" || goal == "ENCHANTS" || goal == "BUFFS" || goal == "PAUSE" || goal == "GOLD" || goal == "HONOR" || goal == "REROLL19" || goal == "REROLL" || starts("WSG10:"))
            CHECK(SecondCriterion(of) == id && IsLevel19(of) == (of != HOUSE_ALWAYS_WINS));
        else if (goal == "FISH")
        {
            bool found = false;
            for (FishStep const& step : FISH_STEPS)
                found |= step.criterion == id && step.achievement == of && step.fish == std::stoul(r[4]);
            CHECK(found && asset == MadeUpAsset(id));
        }
        else if (goal == "LEVEL19")
            CHECK(IsLevel19(of));
        else
            CHECK(goal.empty() && !IsMadeUpAsset(asset) && !p);
        if (goal.empty())
            CHECK(!IsLevel19(of));
    }
    for (uint32 id = Journal::ZoneQuests::FIRST_META; id <= Journal::ZoneQuests::LAST_META; ++id)
        CHECK(next[id] == Journal::ZoneQuests::PartsOf(id).size());
    // A fixed number of recipes stands in the text; the ones worked out at each start name none.
    for (uint32 id = Journal::ProfessionGoals::FIRST; id <= Journal::ProfessionGoals::LAST; ++id)
    {
        Journal::ProfessionGoals::Goal const& g = Journal::ProfessionGoals::Of(id);
        std::string const& text = ach[id][10];
        if (g.what == Journal::ProfessionGoals::STEP || g.what == Journal::ProfessionGoals::BOOK)
            CHECK(text.find(std::to_string(g.count)) != std::string::npos);
        else if (Journal::ProfessionGoals::IsRecipes(g.what) && !g.count)
            CHECK(text.find_first_of("0123456789") == std::string::npos);
    }
    std::set<uint32> credited;
    for (Journal::Dungeons::Encounter const& e : Journal::Dungeons::SCRIPTED)
        credited.insert(e.criterion);
    for (Journal::Dungeons::Encounter const& e : Journal::Dungeons::EITHER)
        credited.insert(e.criterion);
    CHECK(credits == credited.size());
    std::set<uint32> timed;
    for (Journal::Dungeons::Final const& f : Journal::Dungeons::FINALS)
        for (uint32 criterion : { f.deathless, f.timed })
            if (criterion >= 60010) // 20134 and 20183 are retail's (tools/tofu-achievements/retail_kills.tsv)
                timed.insert(criterion);
    CHECK(finals == timed.size());
    CHECK(worldBosses == 15); // eight for all, and seven in the two sets
    std::printf("%zu achievements and %zu criteria checked\n", ach.size(), seen);
}

int main(int argc, char** argv)
{
    for (uint32 objective : OBJECTIVES)
        CHECK(std::string(ObjectiveName(objective)) != ObjectiveName(1));
    // Id and PlaceOf undo each other, no two places share an ID, and nothing else in the range has a place.
    std::set<uint32> ids;
    std::set<uint32> criteria;
    for (TeamId team : { TEAM_ALLIANCE, TEAM_HORDE })
        for (uint8 g = 0; g < GOAL_COUNT; ++g)
        {
            Goal const goal = Goal(g);
            for (uint8 cls = 0; cls <= 12; ++cls)
            {
                uint32 const id = Id(goal, cls, team);
                bool const real = cls == ALL_CLASSES || (cls <= 11 && cls != 10 && !(goal == GOAL_CLASSIC && cls == DEATH_KNIGHT));
                CHECK((id != 0) == real);
                CHECK((CriterionOf(goal, cls, team) != 0) == real);
                if (!id)
                    continue;
                CHECK(ids.insert(id).second);
                CHECK(criteria.insert(CriterionOf(goal, cls, team)).second);
                Place const place = PlaceOf(id);
                CHECK(place && place.goal == goal && place.classId == cls && place.team == team && place.IsAllClasses() == (cls == ALL_CLASSES));
                CHECK(IsOurs(id) && IsClassGoal(id) && IsChallenge(id) && !IsPvp(id) && !IsLevel19(id));
            }
            CHECK((ChallengeOf(goal) != 0) != (StageOf(goal) != 0));
        }
    CHECK(ids.size() == 2 * (10 * 11 - 1));
    for (uint32 id = 0; id <= 65535; ++id)
        CHECK(bool(PlaceOf(id)) == (ids.count(id) != 0));
    CHECK(!PlaceOf(60171) && !PlaceOf(60271) && !PlaceOf(60199) && !PlaceOf(FULL_RUN));
    CHECK(Id(GOAL_COUNT, 1, TEAM_ALLIANCE) == 0 && Id(GOAL_HARDCORE, 10, TEAM_ALLIANCE) == 0 && Id(GOAL_HARDCORE, 1, TEAM_NEUTRAL) == 0);

    // The range tests.
    CHECK(IsChallenge(60000) && IsChallenge(60006) && !IsChallenge(60007) && !IsChallenge(60010) && !IsChallenge(60046) && IsChallenge(FULL_RUN) && IsChallenge(60300) && IsChallenge(60321) && !IsChallenge(60322) && !IsChallenge(9300));
    CHECK(!IsOurs(60005) && !IsOurs(60017) && IsOurs(60018) && IsOurs(60046) && IsOurs(60047) && IsOurs(60056) && !IsOurs(60050) && !IsOurs(60051) && IsOurs(60058) && !IsOurs(60059) && !IsOurs(60099) && !IsChallenge(60047) && IsOurs(FULL_RUN) && IsOurs(60321) && IsOurs(60322) && IsOurs(60398) && IsOurs(60399) && IsOurs(60480) && IsOurs(60481) && IsOurs(60491) && IsOurs(60492) && IsOurs(60502) && IsOurs(60503) && IsOurs(60513) && IsOurs(60514) && !IsOurs(60515) && IsChallenge(60513) && !IsChallenge(60512) && IsOurs(60550) && !IsOurs(60551) && !IsOurs(60589) && IsOurs(FULL_RUNS_ANY) && IsOurs(FULL_RUNS_BOTH) && !IsOurs(60594) && IsChallenge(FULL_RUNS_ANY) && IsChallenge(FULL_RUNS_BOTH) && !IsChallenge(60589) && !IsChallenge(60594) && !IsChallenge(60399));
    CHECK(!IsMadeUpAsset(7937) && !IsMadeUpAsset(900044) && IsMadeUpAsset(FULL_RUN_ASSET));
    CHECK(ObjectiveCriterion(SILITHYST_A, TEAM_ALLIANCE) == 60075 && ObjectiveCriterion(SILITHYST_H, TEAM_HORDE) == 60093 && ObjectiveCriterion(SILITHYST_H, TEAM_ALLIANCE) == 0 && ObjectiveCriterion(0, TEAM_HORDE) == 0);
    CHECK(FigureCriterion(2, TEAM_ALLIANCE) == 0 && FigureCriterion(5, TEAM_HORDE) == 0);

    // The full runs on many characters: 10, 10, 10, and 20 criteria, none used twice but ANY's, which both factions fill.
    std::set<uint32> runs;
    for (uint32 id = FULL_RUNS_ANY; id <= FULL_RUNS_BOTH; ++id)
    {
        std::set<uint32> own;
        for (TeamId team : { TEAM_ALLIANCE, TEAM_HORDE })
            for (uint8 cls : CLASSES)
                if (uint32 const criterion = FullRunsCriterion(id, cls, team))
                    own.insert(criterion);
        CHECK(own.size() == (id == FULL_RUNS_BOTH ? 20u : 10u));
        for (uint32 criterion : own)
            CHECK(runs.insert(criterion).second);
    }
    CHECK(runs.size() == 50 && *runs.begin() == FIRST_FULL_RUNS_CRITERION && *runs.rbegin() == 60249);
    CHECK(!FullRunsCriterion(FULL_RUNS_ALLIANCE, 1, TEAM_HORDE) && !FullRunsCriterion(FULL_RUNS_ANY, 10, TEAM_HORDE) && !FullRunsCriterion(FULL_RUN, 1, TEAM_HORDE));

    // Path of the <class>: 41 criteria in a row, and which deeds count.
    {
        using namespace Journal::Paths;
        std::set<uint32> criteria;
        for (uint8 cls : Journal::Paths::CLASSES)
        {
            CHECK(Journal::Paths::Is(Of(cls)) && Journal::Paths::IsPersonal(Of(cls)) && !IsOurs(Of(cls)) && !IsChallenge(Of(cls)));
            for (uint8 deed = 0; deed < DeedsOf(cls); ++deed)
                CHECK(criteria.insert(Criterion(cls, deed)).second);
            CHECK(!Criterion(cls, DeedsOf(cls)) && criteria.insert(AllCriterion(cls)).second);
        }
        CHECK(criteria.size() == 41 && *criteria.begin() == 60250 && *criteria.rbegin() == 60290);
        CHECK(!Of(0) && !Of(10) && !Of(12) && !Journal::Paths::Is(ALL) && Journal::Paths::IsPersonal(ALL) && !Journal::Paths::IsPersonal(9319) && !Journal::Paths::IsPersonal(9329));

        using Four = std::array<bool, MAX_DEEDS>;
        Four const none{};
        CHECK((Counted({ 1, 1, 1, 0 }, none) == Four{ true, false, false, false }));        // one specialization for everything: one deed
        CHECK((Counted({ 1, 3, 1, 0 }, none) == Four{ true, true, false, false }));
        CHECK((Counted({ 1, 3, 2, 0 }, Four{ true, false, true, false }) == Four{ true, false, true, false })); // what counted goes on counting
        CHECK((Counted({ 1, 7, 2, 0 }, Four{ true, false, true, false }) == Four{ true, true, true, false }));
        CHECK((Counted({ 1, 2, 2, 2 }, none) == Four{ true, true, false, false }));
        CHECK((Counted({ 1, 6, 8, 6 }, none) == Four{ true, true, true, true }));           // a druid: the Lich King in two of them
        CHECK((Counted({ 1, 3, 3, 0 }, none) == Four{ true, true, false, false }));
        // What the page says: the specialization each part counts for, and the others it was done in.
        using Specs = std::array<uint8, MAX_DEEDS>;
        CHECK((Assigned({ 1, 2, 4, 0 }, none) == Specs{ 0, 1, 2, NO_SPEC }));
        CHECK((Assigned({ 1, 3, 1, 0 }, none) == Specs{ 0, 1, NO_SPEC, NO_SPEC }));
        CHECK(Others({ 1, 3, 1, 0 }, Assigned({ 1, 3, 1, 0 }, none), DEED_LICH_KING) == 1 && Others({ 1, 3, 1, 0 }, Assigned({ 1, 3, 1, 0 }, none), DEED_ARENA) == 1);
        {
            Specs const druid = Assigned({ 1, 6, 8, 6 }, none);
            CHECK(druid[DEED_LEVEL] == 0 && druid[DEED_ARENA] == 3 && druid[DEED_LICH_KING] + druid[DEED_LICH_KING_AGAIN] == 3 && !Others({ 1, 6, 8, 6 }, druid, DEED_LICH_KING) && !Others({ 1, 6, 8, 6 }, druid, DEED_LICH_KING_AGAIN));
            CHECK(!Others({ 1, 2, 0, 2 }, Assigned({ 1, 2, 0, 2 }, none), DEED_LICH_KING_AGAIN)); // one kill is not listed twice
            CHECK(Others({ 1, 1, 0, 1 }, Assigned({ 1, 1, 0, 1 }, none), DEED_LICH_KING) == 1 && !Others({ 1, 1, 0, 1 }, Assigned({ 1, 1, 0, 1 }, none), DEED_LICH_KING_AGAIN));
        }
        // Over every way to have done them: never more than there are specializations, as many as can be, and never fewer after another deed.
        for (uint32 all = 0; all < 512; ++all)
        {
            Masks const masks = { uint8(all & 7), uint8(all >> 3 & 7), uint8(all >> 6 & 7), 0 };
            Four const now = Counted(masks, none);
            uint32 best = 0;
            for (uint8 a = 0; a < 4; ++a)
                for (uint8 b = 0; b < 4; ++b)
                    for (uint8 c = 0; c < 4; ++c)
                    {
                        auto ok = [&](uint8 deed, uint8 spec) { return spec == 3 || (masks[deed] & (1 << spec)); };
                        if (ok(0, a) && ok(1, b) && ok(2, c) && (a == 3 || (a != b && a != c)) && (b == 3 || b != c))
                            best = std::max<uint32>(best, (a != 3) + (b != 3) + (c != 3));
                    }
            CHECK(uint32(now[0] + now[1] + now[2]) == best && !now[3]);
            for (uint32 more = 0; more < 9; ++more)
            {
                Masks next = masks;
                next[more / 3] |= uint8(1 << more % 3);
                Four const later = Counted(next, now);
                for (uint8 deed = 0; deed < 3; ++deed)
                    CHECK(!now[deed] || later[deed]);
            }
        }
    }

    // Dungeons: every part belongs to a final boss, and each instance and difficulty has a final boss of its own.
    for (Journal::Dungeons::Part const& p : Journal::Dungeons::PARTS)
        CHECK(p.creature != p.final && Journal::Dungeons::FinalOf(p.creature) == p.final && Journal::Dungeons::FinalOf(p.final) == p.final);
    std::set<std::array<int64, 3>> finals;
    for (Journal::Dungeons::Final const& f : Journal::Dungeons::FINALS)
        CHECK(finals.insert({ f.creature, f.map, f.mode }).second && f.deathless && bool(f.timed) == bool(f.seconds) && Journal::Dungeons::HasFinal(f.map));
    for (Journal::Dungeons::Beaten const& b : Journal::Dungeons::BEATEN)
        CHECK(b.spell && Journal::Dungeons::FinalOf(b.final) == b.final);
    CHECK(Journal::Dungeons::FinalOf(17537) == 17536 && !Journal::Dungeons::FinalOf(1) && !Journal::Dungeons::HasFinal(0));
    CHECK(Journal::WorldBossGoals::Allows(63, 60) && !Journal::WorldBossGoals::Allows(63, 61) && Journal::WorldBossGoals::Allows(73, 70) && !Journal::WorldBossGoals::Allows(73, 71));
    CHECK(Journal::Dungeons::Is(9390) && Journal::Dungeons::Is(9423) && !Journal::Dungeons::Is(9391));

    if (argc > 2)
        CheckTables(argv[1], argv[2]);
    std::printf(failed ? "%d checks FAILED\n" : "goals_test: all checks passed\n", failed);
    return failed ? 1 : 0;
}
