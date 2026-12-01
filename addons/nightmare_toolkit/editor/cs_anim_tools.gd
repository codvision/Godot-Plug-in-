@tool
extends RefCounted
## Animation track maintenance for the CharacterSystem.
## rebind(): points every bone track of an AnimationPlayer to the CURRENT skeleton
## (fixes "couldn't resolve track" after swapping/renaming the model) and removes
## tracks of bones that don't exist in the skeleton.

static var _norm_re := RegEx.create_from_string("^mixamorig\\d*[:_\\s]?")


## Normalized bone name to compare skeletons (mixamorig:Hips = mixamorig_Hips = Hips).
static func norm_bone(bone: String) -> String:
	var s := _norm_re.sub(bone.to_lower(), "")
	var out := ""
	for ch in s:
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			out += ch
	return out


static func find_skeleton(n: Node) -> Skeleton3D:
	if n == null:
		return null
	if n is Skeleton3D:
		return n as Skeleton3D
	for c in n.get_children():
		var r := find_skeleton(c)
		if r:
			return r
	return null


## Returns {"fixed": int, "removed": int, "animations": int, "skipped_libs": int}.
static func rebind(ap: AnimationPlayer, skel: Skeleton3D) -> Dictionary:
	var result := {"fixed": 0, "removed": 0, "animations": 0, "skipped_libs": 0}
	if ap == null or skel == null:
		return result
	var root := ap.get_node_or_null(ap.root_node)
	if root == null:
		root = ap.get_parent()
	var skel_path := String(root.get_path_to(skel))
	var bone_map := {}
	for i in skel.get_bone_count():
		bone_map[norm_bone(skel.get_bone_name(i))] = skel.get_bone_name(i)

	for lib_name in ap.get_animation_library_list():
		var lib := ap.get_animation_library(lib_name)
		if lib == null:
			continue
		# Libraries that live inside an imported file (.glb/.fbx) are read-only: skip.
		var path := lib.resource_path
		var external_file := path != "" and not path.contains("::")
		var imported_sub := path.contains("::") and not path.get_slice("::", 0).ends_with(".tscn") and not path.get_slice("::", 0).ends_with(".scn")
		if imported_sub:
			result.skipped_libs += 1
			continue
		var lib_changed := false
		for an in lib.get_animation_list():
			var a := lib.get_animation(an)
			if a == null:
				continue
			var changed := false
			for i in range(a.get_track_count() - 1, -1, -1):
				var t := a.track_get_type(i)
				if not t in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
					continue
				var tp := a.track_get_path(i)
				var bone := tp.get_concatenated_subnames()
				if bone == "":
					continue
				var node := root.get_node_or_null(NodePath(tp.get_concatenated_names()))
				if node == skel and skel.find_bone(bone) >= 0:
					continue  # already fine
				var key := norm_bone(bone)
				if bone_map.has(key):
					a.track_set_path(i, NodePath("%s:%s" % [skel_path, bone_map[key]]))
					result.fixed += 1
				else:
					a.remove_track(i)
					result.removed += 1
				changed = true
			if changed:
				result.animations += 1
				lib_changed = true
		if lib_changed and external_file:
			ResourceSaver.save(lib, path)
	return result


## Human readable summary of a rebind() result.
static func summary(r: Dictionary) -> String:
	if r.fixed == 0 and r.removed == 0:
		return "All animation tracks already point to the current skeleton."
	var s := "%d animation(s) updated: %d track(s) rebound, %d track(s) of missing bones removed." % [r.animations, r.fixed, r.removed]
	if r.skipped_libs > 0:
		s += " %d library(ies) inside imported model files were left untouched." % r.skipped_libs
	return s
