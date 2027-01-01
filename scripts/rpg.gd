extends "res://scripts/gun.gd"

var pose: LauncherPose


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	state.angular_velocity = state.angular_velocity.limit_length(24.0)


func follow_hand(hand: BoneAttachment3D, player: CharacterBody3D) -> void:
	if holder != player:
		pose = LauncherPose.new()
		pose.weapon = self
		hand.get_parent().add_child(pose)
	super(hand, player)


func release_hand() -> void:
	if pose:
		pose.active = false
		pose.queue_free()
		pose = null
	if ammo > 0 and holder:
		# Lay the long tube across the drop direction, clear of the player's capsule.
		var forward: Vector3 = holder.visual.global_basis.z.normalized()
		global_transform = Transform3D(Basis.looking_at(forward.cross(Vector3.UP), Vector3.UP),
				holder.global_position + forward * 0.85 + Vector3.UP * 0.95)
	super()


# Applied after Mixamo playback. The skeleton restores the original poses each frame.
class LauncherPose extends SkeletonModifier3D:
	var weapon: RigidBody3D
	var arms: Array[PackedInt32Array] = []


	func _ready() -> void:
		for side in ["Right", "Left"]:
			var chain := PackedInt32Array()
			for joint in ["Shoulder", "Arm", "ForeArm", "Hand"]:
				chain.append(get_skeleton().find_bone("mixamorig_" + side + joint))
			arms.append(chain)


	func _process_modification() -> void:
		if not is_instance_valid(weapon) or not weapon.holder or weapon.holder.dash_left > 0:
			return
		var sk := get_skeleton()
		var hips := sk.find_bone("mixamorig_Hips")
		# Turn only the rendered stance with the barrel, leaving movement and camera free.
		var root := sk.get_bone_global_pose(hips)
		var axis: Vector3 = sk.global_basis.inverse() * weapon.aim.z
		root.basis = Basis(Vector3.UP, atan2(axis.x, axis.z) - 0.69) * root.basis
		sk.set_bone_global_pose(hips, root)
		var shoulder := sk.to_global(sk.get_bone_global_pose(arms[0][0]).origin)
		var rear: Vector3 = shoulder + weapon.aim * Vector3(-0.27, -0.18, 0.20)
		_reach(sk, arms[0], sk.to_local(rear))
		_reach(sk, arms[1], sk.to_local(rear + weapon.aim.z * 0.235))


	func _reach(sk: Skeleton3D, chain: PackedInt32Array, goal: Vector3) -> void:
		# Rotate joints toward each grip without changing bone lengths or scales.
		var palm_offset: Vector3 = weapon.PALM / sk.global_basis.get_scale().x
		for i in 5:
			for j in 3:
				var palm := sk.get_bone_global_pose(chain[3])
				var end: Vector3 = palm.origin + palm.basis.orthonormalized() * palm_offset
				var joint := sk.get_bone_global_pose(chain[j])
				var turn := Quaternion((end - joint.origin).normalized(), (goal - joint.origin).normalized())
				joint.basis = Basis(Quaternion.IDENTITY.slerp(turn, 0.31 if j == 0 else 0.65)) * joint.basis
				sk.set_bone_global_pose(chain[j], joint)
