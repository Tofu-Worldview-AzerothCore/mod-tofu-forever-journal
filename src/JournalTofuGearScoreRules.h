/*
 * mod-forever-journal, Tofu Worldview fork: GearScore and the average item level, for a character the client can't look at. The numbers and every rounding are those of addon/Journal/TofuGearScore.lua (GearScoreLite 3x04's): change both together. Standard headers only; tested by tools/gear_score_test.cpp.
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_GEAR_SCORE_RULES_H
#define MOD_JOURNAL_TOFU_GEAR_SCORE_RULES_H

#include <cmath>
#include <cstdint>
#include <vector>

namespace Journal::GearScore
{
    // The core's inventory types that the rules name.
    enum Type : std::uint32_t
    {
        TYPE_TWO_HANDS = 17,
    };

    // Worn slots, as the core counts them (from 0).
    enum Slot : std::uint32_t
    {
        SLOT_SHIRT = 3,
        SLOT_MAIN_HAND = 15,
        SLOT_OFF_HAND = 16,
        SLOT_RANGED = 17,
        SLOT_TABARD = 18,
    };

    struct Worn
    {
        std::uint32_t slot = 0;
        std::uint32_t type = 0;
        std::uint32_t quality = 0;
        std::uint32_t level = 0;
        bool enchanted = false;
    };

    struct Result
    {
        std::uint32_t score = 0;
        double level = 0;
    };

    struct Weight
    {
        double part = -1; // below 0: a type with no score
        bool enchantable = false;
    };

    // What an inventory type weighs, and whether a missing enchant costs score.
    inline Weight WeightOf(std::uint32_t type)
    {
        switch (type)
        {
            case 1: return { 1, true };        // head
            case 2: return { 0.5625, false };  // neck
            case 3: return { 0.75, true };     // shoulders
            case 4: return { 0, false };       // shirt
            case 5: return { 1, true };        // chest
            case 6: return { 0.75, false };    // waist
            case 7: return { 1, true };        // legs
            case 8: return { 0.75, true };     // feet
            case 9: return { 0.5625, true };   // wrists
            case 10: return { 0.75, true };    // hands
            case 11: return { 0.5625, false }; // finger
            case 12: return { 0.5625, false }; // trinket
            case 13: return { 1, true };       // one hand
            case 14: return { 1, true };       // shield
            case 15: return { 0.3164, true };  // bow
            case 16: return { 0.5625, true };  // back
            case TYPE_TWO_HANDS: return { 2, true };
            case 20: return { 1, true };       // robe
            case 21: return { 1, true };       // main hand
            case 22: return { 1, true };       // off hand
            case 23: return { 1, false };      // held in the off hand
            case 25: return { 0.3164, false }; // thrown
            case 26: return { 0.3164, false }; // gun, crossbow, wand
            case 28: return { 0.3164, false }; // relic
            default: return {};
        }
    }

    // One item's score, -1 for one that has none.
    inline double ItemScore(Worn const& item)
    {
        double level = item.level;
        double factor = 1;
        std::uint32_t quality = item.quality;
        if (quality == 5) // legendary
        {
            quality = 4;
            factor = 1.3;
        }
        else if (quality <= 1) // poor and common
        {
            quality = 2;
            factor = 0.005;
        }
        else if (quality == 7) // heirloom
        {
            quality = 3;
            level = 187.05;
        }
        Weight const weight = WeightOf(item.type);
        if (weight.part < 0 || quality < 2 || quality > 4)
            return -1;

        // By quality (uncommon, rare, epic), up to item level 120 and above it: (level - less) / by.
        static constexpr double LOW[3][2] = { { 8, 2 }, { 0.75, 1.8 }, { 26, 1.2 } };
        static constexpr double HIGH[3][2] = { { 73, 1 }, { 81.375, 0.8125 }, { 91.45, 0.65 } };
        double const* rule = (level > 120 ? HIGH : LOW)[quality - 2];
        double score = std::floor((level - rule[0]) / rule[1] * weight.part * 1.8618 * factor);
        if (score < 0)
            score = 0;
        if (weight.enchantable && !item.enchanted)
            score = std::floor(score * (1 + std::floor(-2 * weight.part * 100) / 100 / 100));
        return score;
    }

    // Everything one character wears. Shirt and tabard don't count.
    inline Result Of(std::vector<Worn> const& items, bool hunter)
    {
        // Two-handers in one hand each count half.
        bool offHand = false;
        bool twoHander = false;
        for (Worn const& item : items)
        {
            offHand = offHand || item.slot == SLOT_OFF_HAND;
            twoHander = twoHander || ((item.slot == SLOT_MAIN_HAND || item.slot == SLOT_OFF_HAND) && item.type == TYPE_TWO_HANDS);
        }

        double score = 0;
        double levels = 0;
        std::uint32_t count = 0;
        for (Worn const& item : items)
        {
            if (item.slot >= SLOT_TABARD || item.slot == SLOT_SHIRT)
                continue;
            double points = ItemScore(item);
            bool const melee = item.slot == SLOT_MAIN_HAND || item.slot == SLOT_OFF_HAND;
            // A hunter's ranged weapon counts for more and its melee weapons for less.
            if (hunter && melee)
                points *= 0.3164;
            if (hunter && item.slot == SLOT_RANGED)
                points *= 5.3224;
            if (melee && offHand && twoHander)
                points *= 0.5;
            score += points;
            levels += item.level;
            ++count;
        }
        Result result;
        result.score = score > 0 ? std::uint32_t(score) : 0;
        result.level = count ? levels / count : 0;
        return result;
    }
}

#endif
