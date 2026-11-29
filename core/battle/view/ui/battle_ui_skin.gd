@tool
## The battle UI's art, in one resource: every slot is optional. Anything
## left empty is drawn as a placeholder in code, so the UI works before
## the art exists and each piece can be swapped in on its own.
##
## Sizes are in SCREEN pixels at the game's 1080x768 viewport, the same
## density as the creatures (camera zoom 1: one art pixel = one screen
## pixel). See "docs/Battle System/Battle UI Assets.md" for the full list and sizes.
##
## Make one in the FileSystem (New Resource > BattleUISkin), fill the slots
## you have art for, and set it on the BattleScene node's `ui_skin` (or
## leave it empty to use all placeholders).
class_name BattleUISkin
extends Resource

@export_group("Bars and panels")
## Background of the top bar (1080 x 48). A StyleBoxTexture (9-slice) lets
## one small texture stretch to any width.
@export var top_bar: StyleBox
## Background of the dropdown panels (creature info, battle log), 9-slice.
@export var panel: StyleBox

@export_group("Turn queue")
## Marker of one of YOUR creatures' turns (16 x 16), and the enemy's.
@export var queue_you: Texture2D
@export var queue_enemy: Texture2D
## Drawn under the marker of the turn happening NOW (24 x 24).
@export var queue_current: Texture2D

@export_group("Cards")
## Card frames (112 x 160): the whole card, text is drawn on top.
@export var card_move: Texture2D
@export var card_attack: Texture2D
## Drawn over the card when it's selected (112 x 160, mostly transparent).
@export var card_selected: Texture2D

@export_group("Grit flame")
## The flame, empty and full (64 x 80 each, same outline). The full one is
## revealed from the bottom up, one step per grit point.
@export var flame_empty: Texture2D
@export var flame_full: Texture2D

@export_group("Font")
## Font for all the battle UI text (a pixel font at its native size looks
## best). Empty = Godot's default font.
@export var font: Font
