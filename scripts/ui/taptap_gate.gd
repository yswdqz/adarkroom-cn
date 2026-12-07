# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Derived from A Dark Room (https://github.com/doublespeakgames/adarkroom).

class_name TapTapGate
extends Control

## Polished Privacy Policy Consent & TapTap Login / Anti-Addiction Gate.
##
## Guarantees:
## - Before the user taps "同意并继续", ZERO TapTap SDK initialization or network calls occur.
## - Inline clickable "《隐私政策》" link opens the full policy inside the app (no external browser jump).
## - Auto-sizing compact card layout for consent/auth/retry, scrollable card for full policy text.
## - On desktop, web, headless tests, or open-source Android builds without local credentials,
##   bypasses automatically without blocking gameplay.

signal gate_passed

const PRIVACY_FILE := "user://privacy_consent.json"
const PRIVACY_VERSION := 3
const PLUGIN_NAME := "TapTapCompliancePlugin"

var _backdrop: ColorRect
var _card: PanelContainer
var _title_lbl: Label
var _sep: HSeparator
var _compact_box: VBoxContainer
var _scroll: ScrollContainer
var _scroll_box: VBoxContainer
var _btn_box: VBoxContainer

var _plugin: Object = null
var _plugin_connected: bool = false
var _standalone_privacy_open: bool = false
var _subview_privacy_open: bool = false
var _last_card_mode: String = "" # "privacy" | "auth" | "retry" | "restricted"
var _last_title: String = ""
var _last_message: String = ""
var _passed_once: bool = false

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	_backdrop = ColorRect.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(center)

	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(420, 0)
	center.add_child(_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	_card.add_child(vbox)

	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_size_override("font_size", 20)
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_title_lbl)

	_sep = HSeparator.new()
	vbox.add_child(_sep)

	# Auto-sizing compact body container (used by consent, auth, and retry cards — zero dead space)
	_compact_box = VBoxContainer.new()
	_compact_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_compact_box.add_theme_constant_override("separation", 12)
	vbox.add_child(_compact_box)

	# Scrollable body container (only shown for full multi-section Privacy Policy text)
	_scroll = ScrollContainer.new()
	_scroll.visible = false
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(_scroll)

	var scroll_pad := MarginContainer.new()
	scroll_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_pad.add_theme_constant_override("margin_right", 10)
	scroll_pad.add_theme_constant_override("margin_top", 2)
	scroll_pad.add_theme_constant_override("margin_bottom", 4)
	_scroll.add_child(scroll_pad)

	_scroll_box = VBoxContainer.new()
	_scroll_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll_box.add_theme_constant_override("separation", 8)
	scroll_pad.add_child(_scroll_box)

	_btn_box = VBoxContainer.new()
	_btn_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_box.add_theme_constant_override("separation", 8)
	vbox.add_child(_btn_box)

func apply_theme(dark: bool) -> void:
	var c := ThemeMgr.colors(dark)
	_backdrop.color = Color(0.03, 0.03, 0.03, 0.78) if dark else Color(0.06, 0.06, 0.06, 0.46)
	var card_border := Color(0.93, 0.93, 0.93, 0.24) if dark else Color(0.08, 0.08, 0.08, 0.14)
	var card_sb := ThemeMgr.make_box(c["panel_bg"], card_border, 1, 10, 22, 20)
	card_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.42 if dark else 0.18)
	card_sb.shadow_size = 16
	card_sb.shadow_offset = Vector2(0, 6)
	_card.add_theme_stylebox_override("panel", card_sb)
	_title_lbl.add_theme_color_override("font_color", c["fg"])

func _has_plugin_method(p: Object, method_name: String) -> bool:
	if p == null:
		return false
	if p.has_method("has_java_method"):
		return bool(p.call("has_java_method", method_name))
	return p.has_method(method_name)

func is_sdk_active() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	if not OS.has_feature("android"):
		return false
	if not Engine.has_singleton(PLUGIN_NAME):
		return false
	var p: Object = Engine.get_singleton(PLUGIN_NAME)
	if not _has_plugin_method(p, "isConfigured"):
		return false
	return bool(p.call("isConfigured"))

func has_accepted_privacy() -> bool:
	if not FileAccess.file_exists(PRIVACY_FILE):
		return false
	var f := FileAccess.open(PRIVACY_FILE, FileAccess.READ)
	if f == null:
		return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return false
	return int((parsed as Dictionary).get("accepted_version", 0)) >= PRIVACY_VERSION

func _save_privacy_accepted() -> void:
	var f := FileAccess.open(PRIVACY_FILE, FileAccess.WRITE)
	if f == null:
		return
	var payload := {
		"accepted_version": PRIVACY_VERSION,
		"accepted_unix": int(Time.get_unix_time_from_system()),
	}
	f.store_string(JSON.stringify(payload))
	f.close()

func start_gate() -> void:
	if not is_sdk_active():
		visible = false
		GameState.compliance_paused = false
		_emit_passed_if_needed()
		return

	_ensure_plugin_connected()
	_standalone_privacy_open = false
	_subview_privacy_open = false
	GameState.compliance_paused = true
	visible = true

	if not has_accepted_privacy():
		_show_privacy_consent_card()
	else:
		_begin_auth()

func request_switch_account() -> void:
	if not is_sdk_active():
		return
	_ensure_plugin_connected()
	GameState.save_game()
	_standalone_privacy_open = false
	_subview_privacy_open = false
	GameState.compliance_paused = true
	visible = true
	_show_authenticating_card("正在切换 TapTap 账号…")
	_plugin.call("switchAccount")

func shutdown_sdk() -> void:
	if _has_plugin_method(_plugin, "exitComplianceOnly"):
		_plugin.call("exitComplianceOnly")

func show_standalone_privacy() -> void:
	_standalone_privacy_open = true
	_subview_privacy_open = false
	_render_full_privacy_policy(true)
	visible = true

func try_handle_back() -> bool:
	if not visible:
		return false
	if _standalone_privacy_open:
		_standalone_privacy_open = false
		visible = false
		return true
	if _subview_privacy_open:
		_subview_privacy_open = false
		_restore_last_gate_card()
		return true
	return true

func _ensure_plugin_connected() -> void:
	if _plugin == null and Engine.has_singleton(PLUGIN_NAME):
		_plugin = Engine.get_singleton(PLUGIN_NAME)
	if _plugin != null and not _plugin_connected:
		if _plugin.has_signal("sdk_status"):
			_plugin.connect("sdk_status", Callable(self, "_on_sdk_status_raw"))
		_plugin_connected = true

func _on_sdk_status_raw(status: String, code: int, message: String) -> void:
	call_deferred("_handle_sdk_status", status, code, message)

func _handle_sdk_status(status: String, _code: int, message: String) -> void:
	match status:
		"not_configured":
			visible = false
			GameState.compliance_paused = false
			_emit_passed_if_needed()
		"login_started":
			GameState.compliance_paused = true
			visible = true
			_show_authenticating_card("正在登录 TapTap…")
		"login_success":
			GameState.compliance_paused = true
			visible = true
			_show_authenticating_card("正在验证实名信息…")
		"compliance_passed":
			_standalone_privacy_open = false
			_subview_privacy_open = false
			visible = false
			GameState.compliance_paused = false
			_emit_passed_if_needed()
		"compliance_alert_tip":
			pass
		"compliance_switch_account":
			GameState.save_game()
			GameState.compliance_paused = true
			visible = true
			_show_retry_card("请重新登录", "您已退出当前账号，请重新登录 TapTap 账号继续游玩。", false)
		"compliance_restricted":
			GameState.save_game()
			GameState.compliance_paused = true
			visible = true
			_show_retry_card("防沉迷提示", message + "\n\n您的游戏进度已自动保存在本机。", true)
		"login_cancelled", "login_failed", "compliance_exited", "compliance_network_error", "compliance_realname_stop", "compliance_token_expired", "compliance_other":
			GameState.save_game()
			GameState.compliance_paused = true
			visible = true
			var msg := message if not message.is_empty() else "未能完成 TapTap 登录，请重试。"
			_show_retry_card("登录未完成", msg, false)

func _emit_passed_if_needed() -> void:
	if not _passed_once:
		_passed_once = true
		gate_passed.emit()

func _begin_auth() -> void:
	_show_authenticating_card("正在登录 TapTap…")
	if _plugin != null:
		_plugin.call("initAndLogin")

func _prepare_card(scrollable: bool, scroll_h: float = 0.0) -> void:
	ThemeMgr.clear_children(_compact_box)
	ThemeMgr.clear_children(_scroll_box)
	ThemeMgr.clear_children(_btn_box)
	_scroll.scroll_vertical = 0

	var vp := get_viewport_rect().size
	var w := clampf(vp.x - 64.0, 300.0, 444.0)
	_card.custom_minimum_size = Vector2(w, 0)
	_compact_box.visible = not scrollable
	_scroll.visible = scrollable
	if scrollable:
		_scroll.custom_minimum_size = Vector2(0, scroll_h)

func _accent_hex() -> String:
	return "#e59348" if GameState.dark_mode else "#b85c1b"

func _make_button(txt: String, cb: Callable, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(0, 44)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 15)
	if primary:
		ThemeMgr.style_inverted_button(b, GameState.dark_mode, 12, 8, 6)
	else:
		var c := ThemeMgr.colors(GameState.dark_mode)
		ThemeMgr.style_normal_button(b, GameState.dark_mode, c["border_subtle"], 12, 8, 6)
	b.pressed.connect(cb)
	return b

func _add_button_pair(left_txt: String, left_cb: Callable, right_txt: String, right_cb: Callable) -> void:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 12)
	row.add_child(_make_button(left_txt, left_cb, false))
	row.add_child(_make_button(right_txt, right_cb, true))
	_btn_box.add_child(row)

func _add_paragraph(parent: Control, txt: String, font_size: int = 14, muted: bool = false, centered: bool = false) -> void:
	var lbl := Label.new()
	lbl.text = txt
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", font_size)
	if centered:
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var c := ThemeMgr.colors(GameState.dark_mode)
	lbl.add_theme_color_override("font_color", c["muted"] if muted else c["fg"])
	parent.add_child(lbl)

func _show_privacy_consent_card() -> void:
	_last_card_mode = "privacy"
	_prepare_card(false)
	_sep.visible = true
	_title_lbl.text = "隐私保护指引"

	var c := ThemeMgr.colors(GameState.dark_mode)
	var accent := _accent_hex()

	# Lead text with inline clickable 《隐私政策》 link
	var lead := RichTextLabel.new()
	lead.bbcode_enabled = true
	lead.fit_content = true
	lead.scroll_active = false
	lead.selection_enabled = false
	lead.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lead.add_theme_font_size_override("normal_font_size", 15)
	lead.add_theme_color_override("default_color", c["fg"])
	lead.add_theme_constant_override("line_separation", 4)
	lead.text = "欢迎游玩《A DARK ROOM》。我们非常重视您的个人信息保护，使用前请仔细阅读并同意[url=privacy][color=%s][u]《隐私政策》[/u][/color][/url]。" % accent
	lead.meta_clicked.connect(func(meta: Variant) -> void:
		if str(meta) == "privacy":
			_subview_privacy_open = true
			_render_full_privacy_policy(false)
	)
	_compact_box.add_child(lead)

	# Clean tinted summary box (compact, zero dead space)
	var note_bg := Color("#20211d") if GameState.dark_mode else Color("#f7f6f2")
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", ThemeMgr.make_box(note_bg, c["border_subtle"], 1, 6, 14, 12))
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 6)
	box.add_child(inner)

	_add_paragraph(inner, "· 免费无广告、无内购，游戏进度仅保存在本机。", 13, false)
	_add_paragraph(inner, "· 同意后将联网通过 TapTap 完成登录与实名防沉迷核验，并读取必要设备标识与网络参数。", 13, false)
	_add_paragraph(inner, "· 点击「同意并继续」前，不会发起任何联网或信息收集。", 13, true)
	_compact_box.add_child(box)

	# Commercial standard side-by-side action bar
	_add_button_pair(
		"不同意",
		func() -> void: _quit_app(),
		"同意并继续",
		func() -> void:
			_save_privacy_accepted()
			_begin_auth()
	)

func _show_authenticating_card(msg: String) -> void:
	_last_card_mode = "auth"
	_last_message = msg
	_prepare_card(false)
	_sep.visible = false
	_title_lbl.text = "A DARK ROOM"
	_add_paragraph(_compact_box, msg, 15, true, true)

func _show_retry_card(title: String, msg: String, switch_mode: bool) -> void:
	_last_card_mode = "restricted" if switch_mode else "retry"
	_last_title = title
	_last_message = msg
	_prepare_card(false)
	_sep.visible = true
	_title_lbl.text = title
	_add_paragraph(_compact_box, msg, 14, false, false)

	if switch_mode:
		_add_button_pair(
			"退出游戏",
			func() -> void: _quit_app(),
			"切换账号登录",
			func() -> void: request_switch_account()
		)
	else:
		_add_button_pair(
			"退出游戏",
			func() -> void: _quit_app(),
			"重新登录",
			func() -> void: _begin_auth()
		)

func _restore_last_gate_card() -> void:
	match _last_card_mode:
		"privacy":
			_show_privacy_consent_card()
		"auth":
			_show_authenticating_card(_last_message)
		"restricted":
			_show_retry_card(_last_title, _last_message, true)
		_:
			_show_retry_card(_last_title, _last_message, false)

func _add_policy_section(heading: String, body: String) -> void:
	var sec := VBoxContainer.new()
	sec.add_theme_constant_override("separation", 4)
	_add_paragraph(sec, heading, 14, false)
	_add_paragraph(sec, body, 13, true)
	_scroll_box.add_child(sec)

func _render_full_privacy_policy(standalone: bool) -> void:
	var vp := get_viewport_rect().size
	_prepare_card(true, clampf(vp.y * 0.50, 280.0, 440.0))
	_sep.visible = true
	_title_lbl.text = "《A DARK ROOM》隐私政策"

	_add_paragraph(_scroll_box, "开发者：斩月工作室｜包名：com.adarkroom.godot.cn\n更新与生效日期：2026 年 12 月 8 日", 12, true)
	_add_policy_section(
		"一、个人信息收集的目的、方式与范围",
		"本应用为免费单机文字游戏，无广告、无内购，不设开发者自建服务器，游戏进度与设置仅保存在您的设备本地。\n• 收集目的：为依法落实国家未成年人网络游戏实名认证与防沉迷要求，完成 TapTap 账号登录、实名与防沉迷核验、接口安全校验与风控。\n• 收集方式：仅在您首次启动并明确点击「同意并继续」后初始化 TapTap SDK（TapSDK）。其中电话（手机号码）、验证码、电子邮箱、账号密码、真实姓名与身份证件号码等输入型个人信息，仅在您进入 TapTap 登录或实名认证页面时由您主动填写；设备与网络参数由 SDK 自动采集，均通过加密网络传输至 TapTap 合规服务。\n• 收集范围：\n  1. 用户主动输入信息（输入型个人信息）：TapTap 登录（含网页登录）时主动填写的电话（手机号码）、短信验证码、电子邮箱、账号与密码；账号尚未实名时用于防沉迷核验的真实姓名与有效身份证件号码（身份证号）。上述输入型信息仅由 TapTap 及国家实名认证系统加密核验，开发者不留存明文。\n  2. 设备与系统信息：设备标识符（OAID 开放匿名设备标识符、GAID Google 广告标识符、Android ID / AndroidID 及 TapSDK 匿名设备标识）、设备厂商、型号、操作系统版本、CPU 架构、内存与存储容量、屏幕分辨率、系统语言与时区。\n  3. 网络、应用与账号状态：网络连接状态、网络类型、运营商信息、IP 地址、当前应用包名/版本号/签名信息、TapTap 客户端安装状态与版本号、TapTap 匿名账号标识（openId/unionId）及防沉迷核验状态。仅在您主动使用存档导出/导入功能时读写系统剪切板。"
	)
	_add_policy_section(
		"二、系统权限说明",
		"本应用仅申请基础网络权限（INTERNET 访问网络、ACCESS_NETWORK_STATE 查看网络状态），仅用于在您同意本政策后完成 TapTap 登录与实名防沉迷核验。"
	)
	_add_policy_section(
		"三、第三方 SDK 共享与收集使用规则",
		"• SDK 名称：TapTap SDK（TapSDK，含 tap-core、tap-login、tap-compliance）\n• 提供方：易玩（上海）网络科技有限公司\n• 收集目的：TapTap 账号授权登录（含客户端/网页登录）、实名认证、未成年人防沉迷时段与时长管理、接口安全校验及风控\n• 收集方式：经您明示同意本隐私政策后，通过用户主动输入及 SDK 自动采集并加密传输\n• 收集信息范围：用户主动输入的电话（手机号码）、短信验证码、电子邮箱、账号密码、真实姓名与身份证件号码（未实名校验时）；以及自动采集的 OAID（开放匿名设备标识符）、GAID（Google 广告标识符）、Android ID（AndroidID）、TapSDK 匿名设备标识、设备厂商与型号、操作系统版本、CPU/内存/存储/屏幕等基础设备参数、系统语言与时区、网络状态与网络类型、运营商信息、IP 地址、当前应用包名/版本号/签名信息、TapTap 客户端安装状态与版本号、TapTap 匿名账号标识（openId/unionId）及防沉迷核验结果\n• 隐私政策：https://www.taptap.cn/doc/privacy-policy"
	)
	_add_policy_section(
		"四、数据删除、账号注销与未成年人保护",
		"本应用适龄提示为 12+，严格执行国家防沉迷规定。您可随时在「更多」中清空进度、切换账号或查阅本政策；在系统设置中清除应用数据或卸载即可删除全部本地数据；如需撤回授权或注销 TapTap 账号，可在 TapTap 客户端/官网账户设置中操作，或通过下方邮箱联系协助。"
	)
	_add_policy_section(
		"五、联系我们",
		"开发者：斩月工作室｜联系邮箱：yswdqz@gmail.com"
	)

	if standalone:
		_btn_box.add_child(_make_button("我知道了", func() -> void:
			_standalone_privacy_open = false
			visible = false
		, true))
	else:
		_btn_box.add_child(_make_button("返回", func() -> void:
			_subview_privacy_open = false
			_restore_last_gate_card()
		, true))

func _quit_app() -> void:
	GameState.save_game()
	shutdown_sdk()
	get_tree().quit()
