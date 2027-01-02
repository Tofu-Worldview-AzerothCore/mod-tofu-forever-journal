# mod-forever-journal, Tofu Worldview fork: what the core this is built with has of Tofu's core patches, for the patches that mark themselves in no header. The core's modules/CMakeLists.txt includes this file, after the modules target.
#
# Core patch 0012 (Tofu.Crafting.CrafterTools) is in Spell.cpp alone. Only JournalTofuCrafting.cpp asks for it, so only that file is compiled with the definition. Configure again after the patch was put on or taken off; Update Source.bat always does.
set(TOFU_SPELL_CPP "${CMAKE_SOURCE_DIR}/src/server/game/Spells/Spell.cpp")
file(STRINGS "${TOFU_SPELL_CPP}" TOFU_PATCH_0012 REGEX "TofuHasTool\\)\\(Player const")
if (TOFU_PATCH_0012)
  set_property(SOURCE "${CMAKE_CURRENT_LIST_DIR}/src/JournalTofuCrafting.cpp" APPEND PROPERTY COMPILE_DEFINITIONS TOFU_CORE_PATCH_0012_CRAFTER_TOOLS)
  message(STATUS "mod-forever-journal: core patch 0012 (crafter tools) found")
endif()
