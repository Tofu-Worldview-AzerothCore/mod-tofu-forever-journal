/*
 * mod-forever-journal, Tofu Worldview fork: where the player is, for the arrow on the Journal's own instance maps. Addon side: addon/Journal/TofuInstanceMap.lua.
 *
 * The 3.3.5a client gives a player's place only on maps it has itself, and it has none of the Classic and Burning Crusade instances. Everything else on these maps is in the addon's InstanceMapData.lua.
 *
 *   DMP:<req>  -> DMPR:<req>:<map>:<x>:<y>:<z>:<facing>, DMPE; ERR:<req>:none outside of dungeons and raids
 *
 * Asked every 2 seconds while the Map tab is open inside an instance.
 *
 * Released under the MIT License.
 */

#include "Journal.h"
#include "JournalTofu.h"

#include "Map.h"
#include "Player.h"
#include "StringFormat.h"

void AddJournalTofuInstanceMap()
{
    Journal::RegisterCommand("DMP", [](Player* player, std::string_view, std::string const& req, std::vector<std::string_view> const&)
    {
        Map const* map = player->FindMap();
        if (!map || !map->IsDungeon())
        {
            Journal::SendError(player, req, "none");
            return;
        }
        Journal::Send(player, Acore::StringFormat("DMPR:{}:{}:{:.1f}:{:.1f}:{:.1f}:{:.2f}", req, map->GetId(), player->GetPositionX(), player->GetPositionY(), player->GetPositionZ(), player->GetOrientation()));
        Journal::Send(player, "DMPE:" + req);
    }, 0.5f);
}
