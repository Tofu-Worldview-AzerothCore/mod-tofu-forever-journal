/*
 * mod-forever-journal, Tofu Worldview fork: what a full raid gives a character, for Assume Raid Buffs of the Equipment page (JournalTofuDressing.h puts the buffs on, JournalTofuStats.cpp counts the debuffs on the target).
 *
 * Only what other players give by being there: no flasks, food, scrolls, or drums, and nothing that lasts for seconds, such as Bloodlust. Each at the highest rank a caster of the character's level has, without the caster's own talents that improve it. Left out: Blessing of Sanctuary and Renewed Hope, whose part is a script's.
 *
 * Released under the MIT License.
 */

#ifndef JOURNAL_TOFU_RAID_BUFFS_H
#define JOURNAL_TOFU_RAID_BUFFS_H

#include "ObjectGuid.h"
#include "Player.h"
#include "SpellAuras.h"
#include "SpellInfo.h"
#include "SpellMgr.h"
#include <vector>

namespace Journal::RaidBuffs
{
    struct Rank { uint8 level; uint32 spell; };
    struct Buff { uint8 effects; std::vector<Rank> ranks; };

    // effects: a bit for each effect of the spell that counts. The better one of a pair that does not add up comes first. The levels are Spell.dbc's; for a talent, where its tree reaches it.
    inline std::vector<Buff> const& List()
    {
        static std::vector<Buff> const list =
        {
            { 1, { { 20, 20217 } } }, // Blessing of Kings
            { 7, { { 1, 1126 }, { 10, 5232 }, { 20, 6756 }, { 30, 5234 }, { 40, 8907 }, { 50, 9884 }, { 60, 9885 }, { 70, 26990 }, { 80, 48469 } } }, // Mark of the Wild
            { 1, { { 1, 1243 }, { 12, 1244 }, { 24, 1245 }, { 36, 2791 }, { 48, 10937 }, { 60, 10938 }, { 70, 25389 }, { 80, 48161 } } }, // Power Word: Fortitude
            { 1, { { 1, 1459 }, { 14, 1460 }, { 28, 1461 }, { 42, 10156 }, { 56, 10157 }, { 70, 27126 }, { 80, 42995 } } }, // Arcane Intellect
            { 1, { { 30, 14752 }, { 40, 14818 }, { 50, 14819 }, { 60, 27841 }, { 70, 25312 }, { 80, 48073 } } }, // Divine Spirit
            { 3, { { 4, 19740 }, { 12, 19834 }, { 22, 19835 }, { 32, 19836 }, { 42, 19837 }, { 52, 19838 }, { 60, 25291 }, { 70, 27140 }, { 73, 48931 }, { 79, 48932 } } }, // Blessing of Might
            { 1, { { 14, 19742 }, { 24, 19850 }, { 34, 19852 }, { 44, 19853 }, { 54, 19854 }, { 60, 25290 }, { 65, 27142 }, { 71, 48935 }, { 77, 48936 } } }, // Blessing of Wisdom
            { 1, { { 68, 469 }, { 74, 47439 }, { 80, 47440 } } }, // Commanding Shout
            { 3, { { 10, 8076 }, { 24, 8162 }, { 38, 8163 }, { 52, 10441 }, { 60, 25362 }, { 65, 25527 }, { 75, 57621 }, { 80, 58646 } } }, // Strength of Earth
            { 1, { { 1, 465 }, { 10, 10290 }, { 20, 643 }, { 30, 10291 }, { 40, 1032 }, { 50, 10292 }, { 60, 10293 }, { 70, 27149 }, { 74, 48941 }, { 79, 48942 } } }, // Devotion Aura
            { 3, { { 40, 19506 } } }, // Trueshot Aura
            { 1, { { 32, 8515 }, { 55, 55610 } } }, // Windfury Totem, then Improved Icy Talons
            { 1, { { 40, 24932 } } }, // Leader of the Pack
            { 1, { { 45, 50172 } } }, // Improved Moonkin Form
            { 1, { { 40, 24907 } } }, // Moonkin Aura
            { 1, { { 50, 75447 } } }, // Ferocious Inspiration
            { 1, { { 64, 2895 } } }, // Wrath of Air Totem
            { 3, { { 28, 52109 }, { 38, 52110 }, { 48, 52111 }, { 50, 57658 }, { 60, 57660 }, { 70, 57662 }, { 80, 57663 } } }, // Flametongue Totem, then Totem of Wrath
        };
        return list;
    }

    // Whether a buff would not add up with one the character has: it is another rank of it, or the core lets only one of the two count.
    inline bool Clashes(Player* player, SpellInfo const* spell)
    {
        for (auto const& [id, application] : player->GetAppliedAuras())
        {
            SpellInfo const* other = application->GetBase()->GetSpellInfo();
            if (id == spell->Id || spell->IsRankOf(other) || spell->IsAuraExclusiveBySpecificWith(other))
                return true;
            SpellGroupStackRule const rule = sSpellMgr->CheckSpellGroupStackRules(spell, other);
            if (rule != SPELL_GROUP_STACK_RULE_DEFAULT && rule != SPELL_GROUP_STACK_RULE_EXCLUSIVE_FROM_SAME_CASTER)
                return true;
        }
        return false;
    }

    // Calls fn(<spell>, <effects>, <caster>) for every buff the character would get, one at a time, so that each can be put on before the next is looked at. Every one has a caster of its own that is nobody, because a paladin gives one blessing only.
    template <typename Fn>
    void Each(Player* player, Fn&& fn)
    {
        uint32 caster = 0xFFFFFF00;
        for (Buff const& buff : List())
        {
            ++caster;
            uint32 id = 0;
            for (Rank const& rank : buff.ranks)
                if (rank.level <= player->GetLevel())
                    id = rank.spell;
            SpellInfo const* spell = id ? sSpellMgr->GetSpellInfo(id) : nullptr;
            if (spell && !Clashes(player, spell))
                fn(spell, buff.effects, ObjectGuid::Create<HighGuid::Player>(caster));
        }
    }

    // What a raid puts on a boss, from the level at which its casters have it.
    struct Debuffs
    {
        float armor = 1.0f;      // Sunder Armor and Faerie Fire: what is left of it
        float physical = 1.0f;   // Blood Frenzy or Savage Combat
        float magic = 1.0f;      // Curse of the Elements, Earth and Moon, or Ebon Plaguebringer
        float crit = 0.0f;       // Heart of the Crusader, Totem of Wrath, or Master Poisoner
        float spellCrit = 0.0f;  // Improved Scorch, Winter's Chill, or Improved Shadow Bolt
        float spellHit = 0.0f;   // Misery or Improved Faerie Fire
    };

    inline Debuffs OnBoss(uint8 level)
    {
        Debuffs d;
        if (level >= 10)
            d.armor *= 0.8f;
        if (level >= 18)
            d.armor *= 0.95f;
        if (level >= 40)
        {
            d.physical = 1.04f;
            d.crit = 3.0f;
            d.spellCrit = 5.0f;
            d.spellHit = 3.0f;
        }
        if (level >= 60)
            d.magic = 1.13f;
        return d;
    }
}

#endif
