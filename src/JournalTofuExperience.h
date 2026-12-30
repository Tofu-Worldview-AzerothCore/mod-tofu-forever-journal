/*
 * mod-forever-journal, Tofu Worldview fork: what changes the experience a character gets, apart from auras. JournalTofuStats.cpp shows it.
 *
 * Apart from the rest because it includes other modules' headers, whose names clash easily.
 *
 * Released under the MIT License.
 */

#ifndef JOURNAL_TOFU_EXPERIENCE_H
#define JOURNAL_TOFU_EXPERIENCE_H

#include <string>
#include <vector>

class Player;

namespace Journal
{
    enum class ExperienceFrom { KILLS, QUESTS, EXPLORATION };

    struct ExperienceChange
    {
        double percent;   // -100 is none at all; changes multiply
        std::string name;
    };

    // The character's own rate (mod-individual-xp, through mod-tofu-character-services), its challenges (mod-challenge-modes), and what stops all of it. As those modules' OnPlayerGiveXP do it: compare them when one changes. The server's own rates are not in it.
    std::vector<ExperienceChange> ExperienceChanges(Player* player, ExperienceFrom from);
}

#endif
