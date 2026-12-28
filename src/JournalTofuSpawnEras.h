/*
 * mod-forever-journal, Tofu Worldview fork: when mod-individual-progression shows a spawn. Its npc_ipp_* and gobject_ipp_* scripts keep a spawn in the world but hide it from characters outside their stages, so a page that lists spawns asks here. The scripts' stages are ERA_SCRIPTS in JournalQuests.cpp.
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_SPAWN_ERAS_H
#define MOD_JOURNAL_TOFU_SPAWN_ERAS_H

#include "Define.h"
#include <utility>

namespace Journal::Quests
{
    // The stages a script id shows its creature or object at: from the first until the second, which is no longer one of them (255: for good). { 0, 255 } for every other script, and while era locks are off.
    std::pair<uint8, uint8> SpawnEras(uint32 scriptId);

    // The same for a spawn that stands only in one of the module's phases (the Argent Tournament, the Isle of Quel'Danas), by its zone.
    std::pair<uint8, uint8> PhaseEras(uint32 phaseMask, uint32 zone);

    // The stage a quest can no longer be begun at: its own end, or that of a quest it needs first. 0 for never. After Quests::Build.
    uint8 EndOf(uint32 questId);
}

#endif
