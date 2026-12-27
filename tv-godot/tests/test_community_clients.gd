class_name TestCommunityClients extends RefCounted
## Headless unit tests for FirebaseRestClient generic Firestore REST helpers,
## CommunityScenesClient, and CommunityPacksClient using an offline MockHttpTransport.


class MockHttpTransport extends FirebaseRestClient.HttpTransport:
	var calls: Array[Dictionary] = []
	var queued_responses: Array[FirebaseRestClient.HttpResponse] = []
	var responder: Callable = Callable()

	func is_available() -> bool:
		return true

	func push_response(resp: FirebaseRestClient.HttpResponse) -> void:
		queued_responses.append(resp)

	func request(
		method: int,
		url: String,
		headers: PackedStringArray,
		body: String,
		on_complete: Callable
	) -> void:
		calls.append({
			"method": method,
			"url": url,
			"headers": headers,
			"body": body,
		})
		var resp: FirebaseRestClient.HttpResponse = null
		if responder.is_valid():
			resp = responder.call(method, url, headers, body)
		elif not queued_responses.is_empty():
			resp = queued_responses.pop_front()
		else:
			resp = FirebaseRestClient.HttpResponse.make_error("no_mock_response", 500)
		if on_complete.is_valid():
			on_complete.call(resp)


func run_tests(assert_fn: Callable) -> void:
	var temp_dir := _make_temp_cache_dir()
	_test_extract_document_id(assert_fn)
	_test_firestore_rest_helpers(assert_fn)
	_test_community_scenes_client(assert_fn, temp_dir + "/scenes")
	_test_community_packs_client(assert_fn, temp_dir + "/packs")
	_cleanup_dir_recursive(temp_dir)


func _make_temp_cache_dir() -> String:
	var path := "/tmp/playhouse_community_test_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(path)
	return path


func _cleanup_dir_recursive(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			var child := path + "/" + entry
			if dir.current_is_dir():
				_cleanup_dir_recursive(child)
			else:
				DirAccess.remove_absolute(child)
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(path)


func _make_client(transport: MockHttpTransport, with_auth: bool = true) -> FirebaseRestClient:
	var cfg := FirebaseRestClient.FirebaseConfig.new()
	cfg.api_key = "test-api-key"
	cfg.project_id = "test-project"
	var client := FirebaseRestClient.new(cfg, transport)
	if with_auth:
		client.id_token = "mock-id-token"
		client.local_uid = "uid-author-1"
		client.token_expires_at_ms = FirebaseRestClient.current_epoch_ms() + 3_600_000
	return client


func _test_extract_document_id(assert_fn: Callable) -> void:
	assert_fn.call(
		FirebaseRestClient.extract_document_id("projects/p/databases/(default)/documents/community_scenes/abc123") == "abc123",
		"extract_document_id extracts trailing doc ID from full Firestore resource name"
	)
	assert_fn.call(
		FirebaseRestClient.extract_document_id("  doc-only  ") == "doc-only",
		"extract_document_id returns trimmed ID when no slash present"
	)
	assert_fn.call(
		FirebaseRestClient.extract_document_id("") == "",
		"extract_document_id returns empty string for empty input"
	)


func _test_firestore_rest_helpers(assert_fn: Callable) -> void:
	var transport := MockHttpTransport.new()
	var client := _make_client(transport, true)

	# 1. run_query
	var query_doc := {
		"name": "projects/test-project/databases/(default)/documents/community_scenes/scene-1",
		"fields": FirebaseRestClient.encode_firestore_fields({
			"title": "Sunset Loop",
			"likes": 7,
		})["fields"],
	}
	transport.push_response(FirebaseRestClient.HttpResponse.make_ok(
		200,
		JSON.stringify([{"document": query_doc}, {"readTime": "2026-01-01T00:00:00Z"}])
	))
	var query_result := {}
	var q_docs: Array[Dictionary] = []
	client.run_query("community_scenes", "likes", 10, func(ok: bool, docs: Array[Dictionary], err: String) -> void:
		query_result["ok"] = ok
		query_result["err"] = err
		q_docs.assign(docs)
	)
	assert_fn.call(bool(query_result.get("ok", false)), "run_query succeeds")
	assert_fn.call(q_docs.size() == 1 and str(q_docs[0].get("id", "")) == "scene-1", "run_query decodes doc with id")
	assert_fn.call(int(q_docs[0].get("likes", 0)) == 7, "run_query decodes integer fields")
	var last_call: Dictionary = transport.calls[transport.calls.size() - 1]
	assert_fn.call(int(last_call["method"]) == HTTPClient.METHOD_POST, "run_query uses POST")
	assert_fn.call(str(last_call["url"]).ends_with("/documents:runQuery"), "run_query posts to documents:runQuery")

	# 2. create_document
	transport.push_response(FirebaseRestClient.HttpResponse.make_ok(
		200,
		JSON.stringify({
			"name": "projects/test-project/databases/(default)/documents/community_scenes/new-doc-99"
		})
	))
	var create_result := {}
	client.create_document("community_scenes", {"title": "Created"}, func(ok: bool, doc_id: String, err: String) -> void:
		create_result["ok"] = ok
		create_result["doc_id"] = doc_id
		create_result["err"] = err
	)
	assert_fn.call(bool(create_result.get("ok", false)), "create_document succeeds")
	assert_fn.call(str(create_result.get("doc_id", "")) == "new-doc-99", "create_document extracts created document ID")

	# 3. increment_field
	transport.push_response(FirebaseRestClient.HttpResponse.make_ok(200, JSON.stringify({"writeResults": []})))
	var inc_result := {}
	client.increment_field("community_scenes", "new-doc-99", "likes", 1, func(ok: bool, err: String) -> void:
		inc_result["ok"] = ok
		inc_result["err"] = err
	)
	assert_fn.call(bool(inc_result.get("ok", false)), "increment_field succeeds")
	var inc_call: Dictionary = transport.calls[transport.calls.size() - 1]
	assert_fn.call(str(inc_call["url"]).ends_with("/documents:commit"), "increment_field posts to documents:commit")
	var inc_body: Variant = JSON.parse_string(str(inc_call["body"]))
	assert_fn.call(inc_body is Dictionary, "increment_field sends valid JSON")
	var writes: Array = (inc_body as Dictionary).get("writes", [])
	var xform: Dictionary = (writes[0] as Dictionary).get("transform", {})
	var f_xforms: Array = xform.get("fieldTransforms", [])
	assert_fn.call(
		str((f_xforms[0] as Dictionary).get("fieldPath", "")) == "likes"
		and str(((f_xforms[0] as Dictionary).get("increment", {}) as Dictionary).get("integerValue", "")) == "1",
		"increment_field encodes integerValue transform"
	)

	# 4. get_document 404 returns ok=true, doc={}
	transport.push_response(FirebaseRestClient.HttpResponse.make_error("HTTP 404", 404, "{}"))
	var get_404 := {}
	client.get_document("community_scenes", "missing-id", func(ok: bool, doc: Dictionary, err: String) -> void:
		get_404["ok"] = ok
		get_404["doc"] = doc
		get_404["err"] = err
	)
	assert_fn.call(bool(get_404.get("ok", false)) and (get_404.get("doc", {}) as Dictionary).is_empty(), "get_document 404 returns ok=true and empty doc")

	# 5. list_collection + patch_document + delete_document
	transport.push_response(FirebaseRestClient.HttpResponse.make_ok(200, JSON.stringify({"documents": [query_doc]})))
	var list_col_res := {}
	var list_col_docs: Array[Dictionary] = []
	client.list_collection("community_scenes", 25, func(ok: bool, docs: Array[Dictionary], err: String) -> void:
		list_col_res["ok"] = ok
		list_col_res["err"] = err
		list_col_docs.assign(docs)
	)
	assert_fn.call(bool(list_col_res.get("ok", false)) and list_col_docs.size() == 1, "list_collection decodes documents array")

	transport.push_response(FirebaseRestClient.HttpResponse.make_ok(200, "{}"))
	var patch_res := {}
	client.patch_document("community_scenes", "scene-1", {"title": "Updated"}, ["title"], func(ok: bool, err: String) -> void:
		patch_res["ok"] = ok
		patch_res["err"] = err
	)
	assert_fn.call(bool(patch_res.get("ok", false)), "patch_document succeeds")
	var patch_call: Dictionary = transport.calls[transport.calls.size() - 1]
	assert_fn.call(str(patch_call["url"]).contains("updateMask.fieldPaths=title"), "patch_document includes updateMask.fieldPaths")

	transport.push_response(FirebaseRestClient.HttpResponse.make_ok(200, "{}"))
	var del_res := {}
	client.delete_document("community_scenes", "scene-1", func(ok: bool, err: String) -> void:
		del_res["ok"] = ok
		del_res["err"] = err
	)
	assert_fn.call(bool(del_res.get("ok", false)), "delete_document succeeds")


func _test_community_scenes_client(assert_fn: Callable, cache_dir: String) -> void:
	var transport := MockHttpTransport.new()
	var client := _make_client(transport, true)
	var scenes_client := CommunityScenesClient.new(client, cache_dir, true)
	scenes_client.clear_cache()

	var base_scene := SceneLoader.get_default_factory_scene()
	var raw_doc_1 := {
		"name": "projects/test-project/databases/(default)/documents/community_scenes/cs-1",
		"fields": FirebaseRestClient.encode_firestore_fields({
			"authorUid": "uid-a",
			"authorName": "Alex",
			"title": "Neon Night Run",
			"description": "Fast midnight dash",
			"tags": ["night", "neon"],
			"featured": true,
			"likes": 12,
			"createdAt": 1700000000100,
			"scene": {
				"schemaVersion": 6,
				"id": "community-cs-1",
				"name": "Neon Night Run",
				"stage": {"id": "over-sea", "lighting": "night"},
				"event": {"id": "race"},
				"finale": {"id": "water-splash"},
				"toyBox": "rainbow-classic",
			},
		})["fields"],
	}
	var raw_doc_2 := {
		"name": "projects/test-project/databases/(default)/documents/community_scenes/cs-2",
		"fields": FirebaseRestClient.encode_firestore_fields({
			"authorUid": "uid-b",
			"authorName": "Bea",
			"title": "Sunny Sprint",
			"description": "Daylight sprint",
			"tags": ["day"],
			"featured": false,
			"likes": 3,
			"createdAt": 1700000000200,
			"scene": base_scene.to_dict(),
		})["fields"],
	}

	# list_scenes + filter/sort/tag
	transport.push_response(FirebaseRestClient.HttpResponse.make_ok(
		200,
		JSON.stringify([{"document": raw_doc_1}, {"document": raw_doc_2}])
	))
	var list_res := {}
	var listed: Array[Dictionary] = []
	scenes_client.list_scenes({"sortBy": "likes"}, func(items: Array[Dictionary], from_cache: bool) -> void:
		list_res["from_cache"] = from_cache
		listed.assign(items)
	)
	assert_fn.call(not bool(list_res.get("from_cache", true)), "list_scenes marks fresh remote response as from_cache=false")
	assert_fn.call(listed.size() == 2 and str(listed[0].get("id", "")) == "cs-1", "list_scenes sorts by likes descending")

	var filtered_night := CommunityScenesClient.filter_scenes(listed, {"tag": "sunset-night", "featuredOnly": true})
	assert_fn.call(filtered_night.size() == 1 and str(filtered_night[0].get("id", "")) == "cs-1", "filter_scenes supports sunset-night alias & featuredOnly")

	var filtered_search := CommunityScenesClient.filter_scenes(listed, {"search": "sunny"})
	assert_fn.call(filtered_search.size() == 1 and str(filtered_search[0].get("id", "")) == "cs-2", "filter_scenes matches search term")

	# fetch_scene found & 404
	transport.push_response(FirebaseRestClient.HttpResponse.make_ok(200, JSON.stringify(raw_doc_1)))
	var fetch_res := {}
	scenes_client.fetch_scene("cs-1", func(rec: Dictionary) -> void:
		fetch_res["rec"] = rec
	)
	var fetched: Dictionary = fetch_res.get("rec", {})
	assert_fn.call(str(fetched.get("id", "")) == "cs-1" and str(fetched.get("title", "")) == "Neon Night Run", "fetch_scene returns sanitized record")

	transport.push_response(FirebaseRestClient.HttpResponse.make_error("HTTP 404", 404, "{}"))
	var not_found_res := {}
	scenes_client.fetch_scene("cs-missing", func(rec: Dictionary) -> void:
		not_found_res["rec"] = rec
	)
	assert_fn.call((not_found_res.get("rec", {"x": 1}) as Dictionary).is_empty(), "fetch_scene returns empty dict on 404")

	# publish_scene validation
	var bad_title := {}
	scenes_client.publish_scene({"title": "A", "authorName": "Sam", "scene": base_scene}, func(ok: bool, _rec: Variant, err: String) -> void:
		bad_title["ok"] = ok
		bad_title["err"] = err
	)
	assert_fn.call(not bool(bad_title.get("ok", true)), "publish_scene rejects title shorter than 2 chars")

	var bad_author := {}
	scenes_client.publish_scene({"title": "Valid Title", "authorName": "", "scene": base_scene}, func(ok: bool, _rec: Variant, err: String) -> void:
		bad_author["ok"] = ok
		bad_author["err"] = err
	)
	assert_fn.call(not bool(bad_author.get("ok", true)), "publish_scene rejects empty authorName")

	# publish_scene success (with anonymous auth flow)
	var unauth_client := _make_client(transport, false)
	var auth_scenes := CommunityScenesClient.new(unauth_client, cache_dir, true)
	transport.push_response(FirebaseRestClient.HttpResponse.make_ok(
		200,
		JSON.stringify({
			"idToken": "anon-token-1",
			"refreshToken": "anon-refresh-1",
			"localId": "uid-anon-42",
			"expiresIn": "3600",
		})
	))
	transport.push_response(FirebaseRestClient.HttpResponse.make_ok(
		200,
		JSON.stringify({
			"name": "projects/test-project/databases/(default)/documents/community_scenes/cs-pub-1"
		})
	))
	var pub_res := {}
	auth_scenes.publish_scene({
		"title": "Published Track",
		"authorName": "RacerX",
		"description": "Cool ramps",
		"tags": ["stunts", "Ramps"],
		"scene": base_scene,
	}, func(ok: bool, rec: Variant, err: String) -> void:
		pub_res["ok"] = ok
		pub_res["rec"] = rec
		pub_res["err"] = err
	)
	assert_fn.call(bool(pub_res.get("ok", false)), "publish_scene succeeds after anonymous auth")
	var pub_rec: Dictionary = pub_res.get("rec", {})
	assert_fn.call(str(pub_rec.get("id", "")) == "cs-pub-1" and str(pub_rec.get("authorUid", "")) == "uid-anon-42", "publish_scene returns created record with authorUid")

	# like_scene dedup + cache increment
	transport.push_response(FirebaseRestClient.HttpResponse.make_ok(200, JSON.stringify({"writeResults": []})))
	var like_1_res := {}
	scenes_client.like_scene("cs-1", func(ok: bool) -> void:
		like_1_res["ok"] = ok
	)
	assert_fn.call(bool(like_1_res.get("ok", false)) and scenes_client.is_liked("cs-1"), "like_scene succeeds and marks scene as liked")

	var like_2_res := {}
	scenes_client.like_scene("cs-1", func(ok: bool) -> void:
		like_2_res["ok"] = ok
	)
	assert_fn.call(not bool(like_2_res.get("ok", true)), "like_scene deduplicates repeated like")

	# offline cache fallback
	var offline_scenes := CommunityScenesClient.new(FirebaseRestClient.new(FirebaseRestClient.FirebaseConfig.new(), transport), cache_dir, true)
	var offline_res := {}
	var cached_items: Array[Dictionary] = []
	offline_scenes.list_scenes({"sortBy": "likes"}, func(items: Array[Dictionary], from_cache: bool) -> void:
		offline_res["from_cache"] = from_cache
		cached_items.assign(items)
	)
	assert_fn.call(bool(offline_res.get("from_cache", false)), "list_scenes falls back to cache when unconfigured")
	assert_fn.call(cached_items.size() >= 2, "offline cache contains persisted scenes")
	var cs1_cached: Dictionary = {}
	for it in cached_items:
		if str(it.get("id", "")) == "cs-1":
			cs1_cached = it
			break
	assert_fn.call(int(cs1_cached.get("likes", 0)) == 13, "like_scene updated cached like count from 12 to 13")

	scenes_client.clear_cache()


func _test_community_packs_client(assert_fn: Callable, cache_dir: String) -> void:
	var transport := MockHttpTransport.new()
	var client := _make_client(transport, true)
	var packs_client := CommunityPacksClient.new(client, cache_dir, true)
	packs_client.clear_cache()

	var slot_a := {
		"chassis": "twin-mill",
		"paintHex": "#ff0055",
		"accentHex": "#ffffff",
		"livery": "clean",
		"wheels": "chrome-5spoke",
		"emergencyGear": "none",
		"preferredRole": "auto",
		"name": "Lead Mill",
		"isDriver": true,
	}
	var slot_b := {
		"chassis": "bone-shaker",
		"paintHex": "#112233",
		"accentHex": "#ffaa00",
		"isDriver": true, # second driver pin should be stripped
	}

	var pack_doc_1 := {
		"name": "projects/test-project/databases/(default)/documents/community_packs/pack-1",
		"fields": FirebaseRestClient.encode_firestore_fields({
			"authorUid": "uid-author-1",
			"authorName": "HostOwner",
			"title": "Retro Muscle",
			"description": "Classic toy muscle",
			"tags": ["retro", "muscle"],
			"likes": 5,
			"createdAt": 1700000000500,
			"slots": [slot_a, slot_b],
		})["fields"],
	}
	var pack_doc_2 := {
		"name": "projects/test-project/databases/(default)/documents/community_packs/pack-2",
		"fields": FirebaseRestClient.encode_firestore_fields({
			"authorUid": "uid-someone-else",
			"authorName": "OtherUser",
			"title": "Police Squad",
			"description": "Interceptors",
			"tags": ["police"],
			"likes": 9,
			"createdAt": 1700000000400,
			"slots": [slot_a],
		})["fields"],
	}

	# list_packs + filter
	transport.push_response(FirebaseRestClient.HttpResponse.make_ok(
		200,
		JSON.stringify([{"document": pack_doc_1}, {"document": pack_doc_2}])
	))
	var list_res := {}
	var listed: Array[Dictionary] = []
	packs_client.list_packs({"sortBy": "likes"}, func(items: Array[Dictionary], from_cache: bool) -> void:
		list_res["from_cache"] = from_cache
		listed.assign(items)
	)
	assert_fn.call(not bool(list_res.get("from_cache", true)) and listed.size() == 2, "list_packs returns remote records")
	assert_fn.call(str(listed[0].get("id", "")) == "pack-2", "list_packs sorts by likes descending")

	var filtered_tag := CommunityPacksClient.filter_packs(listed, {"tag": "retro"})
	assert_fn.call(filtered_tag.size() == 1 and str(filtered_tag[0].get("id", "")) == "pack-1", "filter_packs filters by tag")

	# publish_pack validation + success
	var bad_slots := {}
	packs_client.publish_pack({
		"title": "Empty Pack",
		"authorName": "Host",
		"slots": [],
	}, func(ok: bool, _rec: Dictionary, err: String) -> void:
		bad_slots["ok"] = ok
		bad_slots["err"] = err
	)
	assert_fn.call(not bool(bad_slots.get("ok", true)), "publish_pack rejects empty slots")

	transport.push_response(FirebaseRestClient.HttpResponse.make_ok(
		200,
		JSON.stringify({"name": "projects/test-project/databases/(default)/documents/community_packs/pack-pub-1"})
	))
	var pub_res := {}
	packs_client.publish_pack({
		"title": "Custom Two-Car",
		"authorName": "HostOwner",
		"tags": ["custom"],
		"slots": [slot_a, slot_b],
	}, func(ok: bool, rec: Dictionary, err: String) -> void:
		pub_res["ok"] = ok
		pub_res["rec"] = rec
		pub_res["err"] = err
	)
	assert_fn.call(bool(pub_res.get("ok", false)), "publish_pack succeeds")
	var pub_rec: Dictionary = pub_res.get("rec", {})
	var pub_slots: Array = pub_rec.get("slots", [])
	assert_fn.call(
		pub_slots.size() == 2
		and bool((pub_slots[0] as Dictionary).get("isDriver", false))
		and not bool((pub_slots[1] as Dictionary).get("isDriver", false)),
		"publish_pack sanitizes slots and enforces single driver pin"
	)

	# delete_pack: other author rejected without DELETE call
	var calls_before_reject := transport.calls.size()
	transport.push_response(FirebaseRestClient.HttpResponse.make_ok(200, JSON.stringify(pack_doc_2)))
	var del_other := {}
	packs_client.delete_pack("pack-2", func(ok: bool, err: String) -> void:
		del_other["ok"] = ok
		del_other["err"] = err
	)
	assert_fn.call(not bool(del_other.get("ok", true)), "delete_pack rejects pack owned by another authorUid")
	assert_fn.call(transport.calls.size() == calls_before_reject + 1, "delete_pack does not send DELETE when authorUid mismatches")

	# delete_pack: own pack succeeds and removes from cache
	transport.push_response(FirebaseRestClient.HttpResponse.make_ok(200, JSON.stringify(pack_doc_1)))
	transport.push_response(FirebaseRestClient.HttpResponse.make_ok(200, "{}"))
	var del_own := {}
	packs_client.delete_pack("pack-1", func(ok: bool, err: String) -> void:
		del_own["ok"] = ok
		del_own["err"] = err
	)
	assert_fn.call(bool(del_own.get("ok", false)), "delete_pack deletes pack owned by client.local_uid")

	# like_pack dedup
	transport.push_response(FirebaseRestClient.HttpResponse.make_ok(200, JSON.stringify({"writeResults": []})))
	var liked_1 := {}
	packs_client.like_pack("pack-2", func(ok: bool) -> void:
		liked_1["ok"] = ok
	)
	assert_fn.call(bool(liked_1.get("ok", false)) and packs_client.is_liked("pack-2"), "like_pack succeeds and records liked ID")

	var liked_2 := {}
	packs_client.like_pack("pack-2", func(ok: bool) -> void:
		liked_2["ok"] = ok
	)
	assert_fn.call(not bool(liked_2.get("ok", true)), "like_pack deduplicates repeated like")

	# offline cache fallback (pack-1 was removed by delete_pack; pack-2 & pack-pub-1 remain, pack-2 has 10 likes)
	var offline_packs := CommunityPacksClient.new(FirebaseRestClient.new(FirebaseRestClient.FirebaseConfig.new(), transport), cache_dir, true)
	var off_res := {}
	var off_items: Array[Dictionary] = []
	offline_packs.list_packs({"sortBy": "likes"}, func(items: Array[Dictionary], from_cache: bool) -> void:
		off_res["from_cache"] = from_cache
		off_items.assign(items)
	)
	assert_fn.call(bool(off_res.get("from_cache", false)), "list_packs falls back to cache when unconfigured")
	var found_p1 := false
	var p2_likes := -1
	for item in off_items:
		if str(item.get("id", "")) == "pack-1":
			found_p1 = true
		if str(item.get("id", "")) == "pack-2":
			p2_likes = int(item.get("likes", 0))
	assert_fn.call(not found_p1, "delete_pack removed pack-1 from offline cache")
	assert_fn.call(p2_likes == 10, "like_pack incremented pack-2 cached likes from 9 to 10")

	packs_client.clear_cache()
