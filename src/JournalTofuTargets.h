/*
 * mod-forever-journal, Tofu Worldview fork: which page of the Journal a creature has, so that a quest's or a criterion's target opens it.
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_TARGETS_H
#define MOD_JOURNAL_TOFU_TARGETS_H

#include "Define.h"
#include <optional>
#include <string>

namespace Journal::Targets
{
    // An instance's page or a boss's on it, or a world boss's page; none of them: no page.
    struct Page
    {
        uint32 instance = 0;
        std::optional<uint32> boss; // Index::Place::boss, which is 0 for an instance's first boss
        uint8 variant = 0;          // the difficulty tab, 0 for no particular one
        uint32 world = 0;           // a world boss's base entry

        explicit operator bool() const { return instance || world; }
        bool operator==(Page const& o) const { return instance == o.instance && boss == o.boss && world == o.world; } // whatever the difficulty
    };

    // The boss it is or that gives credit for it, else the one instance all of its spawns are in.
    Page OfCreature(uint32 entry);

    // The one boss that alone gives an item a quest asks for, and its name; no page when anything else gives it too.
    Page OfItem(uint32 item, std::string& name);

    // The fields of a row: <instance>,<boss + 1, 0 for none>,<variant>,<world boss>.
    std::string Fields(Page const& page);
}

void AddJournalTofuTargets();

#endif
