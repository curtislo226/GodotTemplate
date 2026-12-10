extends GutTest

const DomainBoundary := preload("res://tests/support/domain_boundary.gd")
const REVIEW_HINT: String = "Domain 是純邏輯：不繼承 Node、不引用 N 類別、不碰場景樹。要用節點的部分放 scripts/presentation/，依賴只有 Presentation → Domain。"


func test_domain_scripts_do_not_touch_nodes() -> void:
	var found: PackedStringArray = PackedStringArray()
	for path: String in DomainBoundary.scripts():
		for violation: String in DomainBoundary.violations(FileAccess.get_file_as_string(path)):
			found.append("%s:%s" % [path, violation])
	assert_true(found.is_empty(), "scripts/domain/ 碰到了節點：\n%s\n%s" % ["\n".join(found), REVIEW_HINT])


func test_extending_a_node_class_is_a_violation() -> void:
	assert_eq(DomainBoundary.violations("extends Node2D\n").size(), 1)
	assert_eq(DomainBoundary.violations("extends Control\n").size(), 1)
	assert_eq(DomainBoundary.violations("extends NCard\n").size(), 1)


func test_plain_domain_classes_are_allowed() -> void:
	var source: String = "class_name Deck\nextends RefCounted\n\nvar cards: Array[Card] = []\nvar npc_count: int = 0\n"
	assert_eq(DomainBoundary.violations(source), PackedStringArray())


func test_node_access_is_a_violation() -> void:
	assert_eq(DomainBoundary.violations("var card: NCard\n").size(), 1)
	assert_eq(DomainBoundary.violations("var t: Node = get_tree().root\n").size(), 1)
	assert_eq(DomainBoundary.violations("var l: Label = $Title\n").size(), 1)
	assert_eq(DomainBoundary.violations("var p: Node = get_node(\"x\")\n").size(), 1)
