extends RefCounted
## Reuse at most three phone result labels without stealing an active cue.

static func acquire(fx: Node3D, overlay: Control) -> Label:
	fx._float_pool = fx._float_pool.filter(func(item: Label) -> bool: return is_instance_valid(item) and not item.is_queued_for_deletion())
	var label: Label
	for item in fx._float_pool:
		if not item.is_in_group("w42_phone_results"):
			label = item
			break
	if label == null and fx._float_pool.size() >= 3: label = fx._float_pool[0]
	if label == null:
		label = Label.new()
		overlay.add_child(label)
		fx._float_pool.append(label)
	elif label.has_meta("w42_float_tween"):
		var previous: Tween = label.get_meta("w42_float_tween")
		if previous != null and previous.is_running(): previous.kill()
		label.remove_from_group("w42_phone_results")
		for i in range(fx.float_anchors.size() - 1, -1, -1):
			if fx.float_anchors[i].label == label: fx.float_anchors.remove_at(i)
	return label
