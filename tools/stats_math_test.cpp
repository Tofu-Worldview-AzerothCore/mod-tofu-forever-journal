// The arithmetic of the Character Stats tab (src/JournalTofuStatsMath.h). Run: g++ -std=c++20 -Wall -Wextra -I src tools/stats_math_test.cpp -o /tmp/stats_math_test && /tmp/stats_math_test ; expected: stats math test OK.
#include "JournalTofuStatsMath.h"
#include <cstdio>
#include <cstdlib>

static void Near(char const* what, float got, float want, float by = 0.01f)
{
    if (std::fabs(got - want) <= by)
        return;
    std::printf("%s: %f, not %f\n", what, got, want);
    std::exit(1);
}

static void Same(char const* what, int got, int want)
{
    if (got == want)
        return;
    std::printf("%s: %d, not %d\n", what, got, want);
    std::exit(1);
}

// The rating each cap takes at level 80, by the rating table of the server's gtCombatRatings.dbc (read 2026-12-27), with no talents or buffs.
static void Caps()
{
    using namespace Journal::StatsMath;
    float const HIT = 1.0f / 32.78999f, SPELL = 1.0f / 26.23199f, EXPERTISE = 1.0f / 8.1975f, DEFENSE = 1.0f / 4.9185f, HASTE = HIT;
    struct Row { char const* name; int above; bool player; float dodge, parry; int hit, dual, spell, dodged, parried, defense; };
    for (Row const& r : { Row{ "same level", 0, false, 5.0f, 5.0f, 164, 787, 105, 164, 164, 615 }, Row{ "dungeon boss", 2, false, 5.0f, 5.0f, 197, 820, 158, 178, 178, 664 }, Row{ "raid boss", 3, false, 5.85f, 13.4f, 262, 886, 446, 212, 460, 689 }, Row{ "player", 0, true, 5.0f, 5.0f, 164, 787, 105, 164, 164, 0 } })
    {
        int const diff = -5 * r.above;
        float const base = 5.0f + SkillMiss(diff, r.player);
        int const chance = int(std::lround(100.0f - SpellBaseMiss(r.above, r.player ? 7.0f : 11.0f)));
        Same(r.name, LeastRating(base / HIT, [&](int n) { return NeverMisses(base, n * HIT); }), r.hit);
        Same(r.name, LeastRating(0, [&](int n) { return NeverMisses(base + 19.0f, n * HIT); }), r.dual);
        Same(r.name, LeastRating(9000, [&](int n) { return SpellNeverMisses(chance, n * SPELL); }), r.spell);
        Same(r.name, LeastRating(200, [&](int n) { return NeverAvoids(r.dodge, diff, 0, 1.0f, n * EXPERTISE); }), r.dodged);
        Same(r.name, LeastRating(200, [&](int n) { return NeverAvoids(r.parry, diff, 0, 1.0f, n * EXPERTISE); }), r.parried);
        if (r.defense)
            Same(r.name, LeastRating(0, [&](int n) { return NeverCrits(400 + int(n * DEFENSE), 80 + r.above, 0.0f); }), r.defense);
    }
    Same("raid boss, 3% from talents", LeastRating(0, [&](int n) { return SpellNeverMisses(86, n * SPELL); }), 367);
    Same("raid boss, 6% from talents and Misery", LeastRating(0, [&](int n) { return SpellNeverMisses(89, n * SPELL); }), 289);
    Same("raid boss, Weapon Mastery", LeastRating(0, [&](int n) { return NeverAvoids(5.85f, -15, -2, 1.0f, n * EXPERTISE); }), 146);
    Same("raid boss, Survival of the Fittest", LeastRating(0, [&](int n) { return NeverCrits(400 + int(n * DEFENSE), 83, -6.0f); }), 0);
    Same("shortest cooldown", LeastRating(0, [&](int n) { return ShortestCooldown(1.0f + n * HASTE / 100.0f); }), 1635);
    Same("shortest cooldown in a raid", LeastRating(0, [&](int n) { return ShortestCooldown(1.05f * 1.03f * (1.0f + n * HASTE / 100.0f)); }), 1265);
    Same("armor penetration", LeastRating(0, [&](int n) { return n * (1.1f / 15.3953f) >= 100.0f; }), 1400);
    Near("most armor", MostArmor(83.0f), 49905.0f, 0.5f);
    Near("it stops 75%", ArmorStops(MostArmor(83.0f), 83.0f), 0.75f, 0.0001f);
    Near("most resistance", ResistConstant(83.0f) * 3.0f, 1519.5f);
}

int main()
{
    using namespace Journal::StatsMath;
    Caps();
    // A level 80 with full skill against a level 83 boss, a level 80 creature, and a level 80 player.
    Near("boss miss", PhysicalMiss(5.0f, false, -15, false, 0.0f), 8.0f);
    Near("boss dual wield miss", PhysicalMiss(5.0f, true, -15, false, 0.0f), 27.0f);
    Near("same level miss", PhysicalMiss(5.0f, false, 0, false, 0.0f), 5.0f);
    Near("player miss", PhysicalMiss(5.0f, false, 0, true, 0.0f), 5.0f);
    Near("capped", PhysicalMiss(5.0f, false, -15, false, 9.0f), 0.0f);
    Near("boss spell miss", SpellBaseMiss(3, 11.0f), 17.0f);
    Near("same level spell miss", SpellBaseMiss(0, 11.0f), 4.0f);
    Near("+2 spell miss", SpellBaseMiss(2, 11.0f), 6.0f);
    Near("boss crit", SkillCrit(15, false), -4.8f);
    Near("+2 crit", SkillCrit(10, false), -1.2f);
    Near("player crit", SkillCrit(140, true), -5.6f);
    Near("boss spell crit", LevelSpellCrit(3), -2.1f);
    Near("boss glancing", Glancing(15), 24.0f);
    Near("same level glancing", Glancing(0), 6.0f);
    Near("boss glancing kept", GlancingKept(3), 0.75f);
    Near("same level glancing kept", GlancingKept(0), 0.945f);
    Near("boss glancing at worst and at best", GlancingLeast(3) + GlancingMost(3), 1.5f);
    Near("same level glancing at worst", GlancingLeast(0), 0.9f);
    Near("same level glancing at best", GlancingMost(0), 0.99f);
    Swing const s = RollSwing(8.0f, 6.5f, 14.0f, 5.0f, 24.0f, 50.0f);
    Near("crit pushed off the table", s.crit, 42.5f);
    Near("no normal hits left", s.hit, 0.0f);
    Near("boss armor", ArmorStops(10643.0f, 80.0f), 0.4113f, 0.0005f);
    Near("armor cap", ArmorStops(1000000.0f, 80.0f), 0.75f);
    Near("full penetration", ArmorAfterPenetration(10643.0f, 83.0f, 100.0f), 10643.0f - (10643.0f + 16635.0f) / 3.0f, 1.0f);
    Near("penetration of little armor", ArmorAfterPenetration(1000.0f, 80.0f, 100.0f), 0.0f);
    Near("over 100% penetration", ArmorAfterPenetration(10643.0f, 83.0f, 150.0f), ArmorAfterPenetration(10643.0f, 83.0f, 100.0f));
    Near("level resistance", AverageResist(15.0f, 80.0f), 15.0f / 415.0f, 0.0001f);
    Near("boss against resistance", AverageResist(130.0f, 83.0f), 130.0f / 636.5f, 0.0001f);
    Near("crit average", WithCrit(100.0f, 20.0f, 2.0f, 0.0f, 0.0f), 120.0f);
    Near("resilience", WithCrit(100.0f, 0.0f, 2.0f, 0.2f, 0.1f), 90.0f);
    Near("back to back", PerSecond(300.0f, 0.0f, 1.5f, 0.0f), 200.0f);
    Near("damage over time once per duration", PerSecond(0.0f, 1800.0f, 1.5f, 18.0f), 100.0f);
    {
        // A big slow heal, a small fast one, and a heal over 15 seconds that takes one global cooldown.
        Heal const big{ 10000.0, 0.0, 2.5, 2.5, 0.0, 0.0, false }, fast{ 5000.0, 0.0, 1.5, 1.5, 0.0, 0.0, false }, slow{ 0.0, 9000.0, 0.0, 1.5, 0.0, 15.0, false };
        std::vector<unsigned> casts;
        Near("biggest heal", float(BiggestHeal({ fast, big, slow }, casts)), 10000.0f);
        Near("biggest heal is the big one", float(casts[1]), 1.0f);
        Near("four big heals in 10 seconds", float(HealedIn({ big, fast }, 10.0, casts)), 40000.0f);
        Near("a heal that doesn't land in time adds nothing", float(HealedIn({ big }, 2.4, casts)), 0.0f);
        Near("the fast one fills what is left", float(HealedIn({ big, fast }, 4.0, casts)), 15000.0f);
        Near("over time only as far as it gets", float(HealedIn({ slow }, 10.0, casts)), 6000.0f);
        Near("over time again when it is over", float(HealedIn({ slow }, 30.0, casts)), 18000.0f);
        Near("twice in 30 seconds", float(casts[0]), 2.0f);
        Heal const shock{ 6000.0, 0.0, 0.0, 1.5, 6.0, 0.0, false };
        HealedIn({ shock, big }, 15.0, casts);
        Near("a cooldown holds", float(casts[0]), 3.0f);
        // More haste is worth more, also when no further cast fits exactly.
        Heal const quick{ 10000.0, 0.0, 2.4, 2.4, 0.0, 0.0, false };
        if (HealingWithin({ quick }, 10.0, casts) <= HealingWithin({ big }, 10.0, casts))
        {
            std::puts("FAIL: haste adds nothing");
            return 1;
        }
    }
    std::puts("stats math test OK");
}
