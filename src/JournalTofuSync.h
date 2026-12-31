/*
 * mod-forever-journal, Tofu Worldview fork: Sync, which copies what the account has to one character's own game data (claude/cj/core.md, Sync).
 *
 * Built: explored zones and flight paths (Journal::Explore, JournalTofuWorld.h), and achievements, with the titles and reward mail they bring. Which ones: every achievement another character of the account and the same faction earned that this character is able to earn (its faction's or neutral, its class and race, up to its progression stage), but never an honor rank (those follow the rank, Journal::PvpRank), or anything that says what one character did in a challenge or in Progression mode (Journal::Goals::IsChallenge) or how it mastered its class (Journal::Paths::IsPersonal, Path of the <class>), which Grant refuses from any caller. The server's own PvP achievements (60018 to 60046) are copied like the game's; a copy brings its reward letter, as earning it does. A Realm First goes only to a character that has done the same, however long it took (RealmFirstTitles::MayShare). Nothing crosses between the factions, because the Journal counts each achievement once for each. The other faction's version of one is never turned into this faction's own.
 *
 * Released under the MIT License.
 */

#ifndef MOD_JOURNAL_TOFU_SYNC_H
#define MOD_JOURNAL_TOFU_SYNC_H

#include "Define.h"
#include <unordered_set>

class Player;
struct AchievementEntry;

namespace Journal::Sync
{
    // Gives a character an achievement the account already has: the core's own grant (title, reward mail, and the achievements made of it), without the chat lines to the guild and to everyone near, and recorded as a copy (Account::KIND_SYNCED_ACHIEVEMENT), so the character that earned it stays first; an achievement made of copies that completes with it is recorded the same way, but a Realm First comes only when it is the one asked for. The player's own client still learns of it, so its pop-ups are the addon's to mute. False when the core refuses (GM mode, a bot), the character has it, or it is one that says something about one character alone (Journal::Goals::IsChallenge, Journal::Paths::IsPersonal).
    bool Grant(Player* player, AchievementEntry const* ach);

    // Whether this character gets nothing from the account: one that is Oathfallen (mod-challenge-modes: it died on Hardcore). Grant and Honor Rank's Sync ask it.
    bool Closed(Player* player);

    // Whether Grant is giving this character something right now, on this thread.
    bool IsGranting(Player* player);

    // The achievements Sync copied to a character, read from the database at once: for a rare question only (mod-realm-first-titles' login recheck, which must not take a copied raid kill for the character's own).
    std::unordered_set<uint32> Copies(Player* player);
}

#endif
