/*
 * mod-forever-journal, Tofu Worldview fork: see JournalTofuExperience.h.
 *
 * Released under the MIT License.
 */

#include "JournalTofuExperience.h"
#include "Player.h"
#include "StringFormat.h"
#include <cmath>
#include <cstdlib>

#if __has_include("tofu_character_services_api.h")
#include "tofu_character_services_api.h"
#define TOFU_EXPERIENCE_HAS_RATE 1
#endif

#if __has_include("ChallengeModes.h")
#include "ChallengeModes.h"
#define TOFU_EXPERIENCE_HAS_CHALLENGES 1
#endif

#if __has_include("IndividualProgression.h")
#include "IndividualProgression.h"
#define TOFU_EXPERIENCE_HAS_STAGES 1
#endif

namespace Journal
{
    std::vector<ExperienceChange> ExperienceChanges(Player* player, [[maybe_unused]] ExperienceFrom from)
    {
        std::vector<ExperienceChange> out;
        [[maybe_unused]] auto times = [&out](double factor, std::string name)
        {
            if (std::fabs(factor - 1.0) >= 0.0001)
                out.push_back({ (factor - 1.0) * 100.0, std::move(name) });
        };
        if (player->HasPlayerFlag(PLAYER_FLAGS_NO_XP_GAIN))
            out.push_back({ -100.0, "Experience is paused" });
#ifdef TOFU_EXPERIENCE_HAS_RATE
        for (TofuCharServices::Row const& row : TofuCharServices::Overview(player))
            if (row.size() > 1 && row[0] == "xp")
                if (double const rate = std::strtod(row[1].c_str(), nullptr); rate > 0.0)
                    times(rate, Acore::StringFormat("Your Experience Rate, x{:g}", rate));
#endif
#ifdef TOFU_EXPERIENCE_HAS_CHALLENGES
        for (uint8 i = 0; i < CHALLENGE_MODE_COUNT; ++i)
        {
            ChallengeModeSettings const setting = ChallengeModeSettings(i);
            if (!sChallengeModes->challengeEnabledForPlayer(setting, player))
                continue;
            double factor = sChallengeModes->getXpBonusForChallenge(setting);
            if (setting == SETTING_QUEST_XP_ONLY && from != ExperienceFrom::QUESTS)
                factor = from == ExperienceFrom::EXPLORATION ? sChallengeModes->exploreXpMultiplier : 0.0;
            ChallengeDefinition const* def = sChallengeModes->getDefinition(setting);
            times(factor, "Challenge: " + (def ? def->displayName : std::string("?")));
        }
        if (sChallengeModes->isFallen(player))
            out.push_back({ -100.0, "Oathfallen" });
#endif
#ifdef TOFU_EXPERIENCE_HAS_STAGES
        if (sIndividualProgression->enabled && !sIndividualProgression->isExcludedAccount(player))
            for (auto const& [stage, level] : { std::pair{ PROGRESSION_PRE_TBC, 60 }, std::pair{ PROGRESSION_TBC_TIER_5, 70 } })
                if (player->GetLevel() >= level && !sIndividualProgression->hasPassedProgression(player, stage))
                {
                    out.push_back({ -100.0, Acore::StringFormat("Level {} is your stage's limit", level) });
                    break;
                }
#endif
        return out;
    }
}
