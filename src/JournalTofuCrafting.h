/*
 * mod-forever-journal, Tofu Worldview fork: crafting from the Professions tab with any recipe the account knows, making or buying poisons by progression stage, and the tab's Overview (Chris, 2026-12-26; claude/cj/professions/crafting.md). Wire and rules: the header of JournalTofuCrafting.cpp.
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_CRAFTING_H
#define MOD_JOURNAL_TOFU_CRAFTING_H

#include "Define.h"
#include <string>

class Player;

namespace Journal::Crafting
{
    // The progression stage a poison opens at: 0 for one the original game had, Era::TBC, or Era::WOTLK. By the old recipes, not by what vendors show, because vendors hide ready-made poisons before Wrath here.
    uint8 PoisonEra(uint32 item);

    // Whether a character of this stage makes its poisons from materials; from Era::WOTLK on they are bought.
    bool MakesPoisons(uint8 stage);

    // What one poison takes at a stage, <item>*<count> joined by '/'; empty when it is bought or not in the game yet.
    std::string PoisonMaterials(uint32 item, uint8 stage);

    // What one poison costs where it is bought, in copper.
    uint32 PoisonPrice(uint32 item);

    // A SELECT of guid, skill, value, and max for these characters and skills (lists joined by ','), all UNSIGNED: as saved, with the skill points that wait for the character's next login.
    std::string SkillValues(std::string const& guids, std::string const& skills);
}

// AddJournalTofuProfessions calls it, so the recipes are listed first.
void AddJournalTofuCrafting();

#endif
