/*
 * mod-forever-journal, Tofu Worldview fork: the combat arithmetic of the Character Stats tab, as the core does it (Unit.cpp and Object.cpp, read at core 020e207). Standard headers only, so tools/stats_math_test.cpp can check it without a server.
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_STATS_MATH_H
#define MOD_JOURNAL_TOFU_STATS_MATH_H

#include <algorithm>
#include <cmath>
#include <cstddef>
#include <vector>

namespace Journal::StatsMath
{
    // Chances are in percent (8.0 is 8%), shares and factors from 0 to 1.

    // What a missing point of weapon skill adds to the miss chance (Unit::MeleeSpellMissChance). skillDiff: the attacker's weapon skill less the target's level * 5.
    inline float SkillMiss(int skillDiff, bool targetIsPlayer)
    {
        int const diff = -skillDiff;
        if (targetIsPlayer)
            return diff > 0 ? diff * 0.04f : diff * 0.02f;
        return diff > 10 ? 1.0f + (diff - 10) * 0.4f : diff * 0.1f;
    }

    // The miss chance of a swing or a melee or ranged ability, 0 to 60. base: the target's own (5, less what makes it easier to hit).
    inline float PhysicalMiss(float base, bool dualWieldSwing, int skillDiff, bool targetIsPlayer, float hit)
    {
        return std::clamp(base + (dualWieldSwing ? 19.0f : 0.0f) + SkillMiss(skillDiff, targetIsPlayer) - hit, 0.0f, 60.0f);
    }

    // The miss chance of a spell before any hit (WorldObject::MagicSpellHitResult). perLevel: Rate.MissChanceMultiplier.
    inline float SpellBaseMiss(int levelDiff, float perLevel)
    {
        return 100.0f - (levelDiff < 3 ? 96.0f - levelDiff : 94.0f - (levelDiff - 2) * perLevel);
    }

    // What the target's defense takes off a crit chance (Unit::GetCritChanceFromSkillDiff), as a number to add. skillDiff: its defense less the attacker's level * 5.
    inline float SkillCrit(int skillDiff, bool targetIsPlayer)
    {
        if (targetIsPlayer || skillDiff <= 0)
            return -skillDiff * 0.04f;
        return -(skillDiff * 0.12f + (skillDiff >= 15 ? 3.0f : 0.0f));
    }

    // What a higher level creature takes off a spell's crit chance (Unit::SpellTakenCritChance), as a number to add.
    inline float LevelSpellCrit(int levelDiff)
    {
        if (levelDiff == 2)
            return -0.3f;
        return levelDiff >= 3 ? -(2.1f + (levelDiff - 3) * 0.7f) : 0.0f;
    }

    // The chance of a glancing blow. skillDiff: the target's defense less the attacker's weapon skill (at most its level * 5).
    inline float Glancing(int skillDiff)
    {
        return std::clamp(6.0f + skillDiff * 1.2f, 0.0f, 40.0f);
    }

    // The share of damage a glancing blow keeps: at worst, at best, and on average.
    inline float GlancingLeast(int levelDiff)
    {
        return 1.0f - std::clamp(levelDiff, 1, 3) / 10.0f;
    }

    inline float GlancingMost(int levelDiff)
    {
        return 1.0f - std::max(1, std::clamp(levelDiff, 1, 3) * 10 - 10) / 100.0f;
    }

    inline float GlancingKept(int levelDiff)
    {
        return (GlancingLeast(levelDiff) + GlancingMost(levelDiff)) / 2.0f;
    }

    // One white swing: a single roll in this order, each outcome taking what is left of the 100.
    struct Swing
    {
        float miss = 0.0f;
        float dodge = 0.0f;
        float parry = 0.0f;
        float block = 0.0f;
        float glance = 0.0f;
        float crit = 0.0f;
        float hit = 0.0f;
    };

    inline Swing RollSwing(float miss, float dodge, float parry, float block, float glance, float crit)
    {
        float left = 100.0f;
        auto take = [&left](float chance)
        {
            float const got = std::clamp(chance, 0.0f, left);
            left -= got;
            return got;
        };
        Swing s;
        s.miss = take(miss);
        s.dodge = take(dodge);
        s.parry = take(parry);
        s.block = take(block);
        s.glance = take(glance);
        s.crit = take(crit);
        s.hit = left;
        return s;
    }

    inline float ArmorLevel(float level)
    {
        return level > 59.0f ? level + 4.5f * (level - 59.0f) : level;
    }

    // The share of physical damage armor stops (Unit::CalcArmorReducedDamage).
    inline float ArmorStops(float armor, float attackerLevel)
    {
        float const x = 0.1f * std::max(armor, 0.0f) / (8.5f * ArmorLevel(attackerLevel) + 40.0f);
        return std::min(x / (1.0f + x), 0.75f);
    }

    // The armor left after armor penetration (percent).
    inline float ArmorAfterPenetration(float armor, float targetLevel, float penetration)
    {
        armor = std::max(armor, 0.0f);
        float cap = 400.0f + 85.0f * targetLevel;
        if (targetLevel >= 60.0f)
            cap += 4.5f * 85.0f * (targetLevel - 59.0f);
        cap = std::min((armor + cap) / 3.0f, armor);
        return armor - std::min(cap * penetration / 100.0f, cap);
    }

    inline float ResistConstant(float casterLevel)
    {
        return casterLevel > 60.0f ? 150.0f + (casterLevel - 60.0f) * (casterLevel - 67.5f) : casterLevel > 20.0f ? 50.0f + (casterLevel - 20.0f) * 2.5f : 50.0f;
    }

    // The share of a spell's damage resistance stops on average (Unit::GetEffectiveResistChance).
    inline float AverageResist(float resistance, float casterLevel)
    {
        resistance = std::max(resistance, 0.0f);
        return std::min(resistance / (resistance + ResistConstant(casterLevel)), 0.75f);
    }

    // ---- caps: the roll the core makes, with the roundings it makes ----

    // Whether a swing or a melee or ranged ability can never miss. base: its miss chance before any hit. The core counts hundredths of a percent and drops the rest.
    inline bool NeverMisses(float base, float hit)
    {
        return int(std::max(base - hit, 0.0f) * 100.0f) == 0;
    }

    // The same for a spell. chance: whole percents (the levels, talents for the spell, and what is on the target); hit: the character's spell hit. The core rolls 1 to 10000 and misses under the miss chance, so one hundredth is never rolled.
    inline bool SpellNeverMisses(int chance, float hit)
    {
        return chance * 100 + int(hit * 100.0f) >= 9999;
    }

    // Whether the target can never dodge or parry an ability or a swing (Unit::MeleeSpellHitResult, Unit::RollMeleeOutcomeAgainst). flat and factor: the attacker's auras on enemy dodge.
    inline bool NeverAvoids(float chance, int skillDiff, int flat, float factor, float expertise)
    {
        int const less = int(expertise / 4.0f * 100.0f);
        int const ability = int(float(int(chance * 100.0f) - skillDiff * 4 + flat * 100) * factor) - less;
        int const swing = int(float(int(chance * 100.0f) - less + flat * 100) * factor);
        return ability <= 0 && (swing <= 0 || swing - skillDiff * 4 <= 0);
    }

    // Whether a creature can never crit in melee. taken: what else changes its crit chance.
    inline bool NeverCrits(int defense, int attackerLevel, float taken)
    {
        return int((5.0f + taken - (defense - attackerLevel * 5) * 0.04f) * 100.0f) <= 0;
    }

    // Whether spells have the shortest global cooldown, 1 second. factor: how many times faster the character casts.
    inline bool ShortestCooldown(float factor)
    {
        return int(1500.0f / factor) <= 1000;
    }

    // The least rating for which enough(rating) is true, 0 or more.
    template <class Enough>
    int LeastRating(double guess, Enough enough)
    {
        int rating = std::max(0, int(std::min(guess, 100000.0)) - 10);
        while (rating > 0 && enough(rating))
            rating = std::max(0, rating - 100);
        while (rating < 100000 && !enough(rating))
            ++rating;
        return rating;
    }

    // The armor that stops the most armor can, 75%.
    inline float MostArmor(float attackerLevel)
    {
        return 30.0f * (8.5f * ArmorLevel(attackerLevel) + 40.0f);
    }

    // The average damage of something that lands: critFactor is how many times normal a crit does, critCut and cut the shares resilience takes off a crit and off everything.
    inline float WithCrit(float damage, float critChance, float critFactor, float critCut, float cut)
    {
        float const crit = std::clamp(critChance, 0.0f, 100.0f) / 100.0f;
        return damage * ((1.0f - crit) + crit * critFactor * (1.0f - critCut)) * (1.0f - cut);
    }

    // How long an ability keeps its caster busy, and how often it can be used. A damage over time effect used again before it ends starts over, so it adds its whole damage once per duration at most.
    inline float PerSecond(float direct, float overTime, float every, float duration)
    {
        if (every <= 0.0f)
            return 0.0f;
        return direct / every + (overTime > 0.0f ? overTime / std::max(every, duration) : 0.0f);
    }

    // One heal on one target. Times in seconds.
    struct Heal
    {
        double direct = 0.0;
        double overTime = 0.0;
        double cast = 0.0;     // until it lands; for a channel, how long it lasts
        double busy = 1.5;     // until the next can be cast
        double cooldown = 0.0;
        double holds = 0.0;    // of the over time part
        bool channel = false;
    };

    inline double BiggestHeal(std::vector<Heal> const& heals, std::vector<unsigned>& casts)
    {
        std::size_t best = heals.size();
        double most = 0.0;
        for (std::size_t i = 0; i < heals.size(); ++i)
            if (double const value = heals[i].direct + (heals[i].channel ? heals[i].overTime : 0.0); value > most)
            {
                most = value;
                best = i;
            }
        casts.assign(heals.size(), 0);
        if (best < heals.size())
            casts[best] = 1;
        return most;
    }

    // What is healed within a time: at each free moment comes the heal that adds the most for the time it takes, a heal over time only once the last one is over.
    inline double HealedIn(std::vector<Heal> const& heals, double seconds, std::vector<unsigned>& casts)
    {
        std::vector<double> ready(heals.size(), 0.0);
        casts.assign(heals.size(), 0);
        double sum = 0.0;
        double now = 0.0;
        while (now < seconds)
        {
            double const left = seconds - now;
            std::size_t best = heals.size();
            double rate = 0.0, gain = 0.0, next = seconds;
            for (std::size_t i = 0; i < heals.size(); ++i)
            {
                Heal const& h = heals[i];
                if (ready[i] > now + 1e-6)
                {
                    next = std::min(next, ready[i]);
                    continue;
                }
                double adds = 0.0;
                if (h.channel)
                    adds = (h.direct + h.overTime) * (h.cast > 0.0 ? std::min(1.0, left / h.cast) : 1.0);
                else if (h.cast <= left + 1e-6)
                    adds = h.direct + (h.holds > 0.0 ? h.overTime * std::min(1.0, (left - h.cast) / h.holds) : 0.0);
                if (double const each = adds / std::min(h.busy, left); adds > 0.0 && each > rate)
                {
                    rate = each;
                    gain = adds;
                    best = i;
                }
            }
            if (best == heals.size())
            {
                now = next;
                continue;
            }
            Heal const& h = heals[best];
            sum += gain;
            ++casts[best];
            ready[best] = now + std::max({ h.busy, h.cast + h.cooldown, h.overTime > 0.0 && !h.channel ? h.cast + h.holds : 0.0 });
            now += h.busy;
        }
        return sum;
    }

    // Healing per second. The average over times a little shorter and longer, so that it doesn't jump when one more cast just fits. casts: of the time itself.
    inline double HealingWithin(std::vector<Heal> const& heals, double seconds, std::vector<unsigned>& casts)
    {
        constexpr int AROUND = 4;
        double sum = 0.0;
        for (int i = -AROUND; i <= AROUND; ++i)
        {
            double const time = seconds * (1.0 + 0.05 * i);
            sum += HealedIn(heals, time, casts) / time;
        }
        HealedIn(heals, seconds, casts);
        return sum / (2 * AROUND + 1);
    }
}

#endif
