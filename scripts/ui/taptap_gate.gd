# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Derived from A Dark Room (https://github.com/doublespeakgames/adarkroom).

class_name TapTapGate
extends Control

## Minimalist Privacy Policy Consent & TapTap Login / Anti-Addiction Gate.
##
## Guarantees:
## - Before the user taps "同意并继续", ZERO TapTap initialization or network calls occur.
## - Immediately after consent (and on subsequent launches), automatically launches TapTap
##   login & compliance verification; hides seamlessly once verified, or shows a clean retry card on failure.
## - On desktop, web, headless tests, or open-source Android builds without local credentials,
##   bypasses automatically without blocking gameplay.

signal gate_passed

const PRIVACY_FILE := "user://privacy_consent.json"
const PRIVACY_VERSION := 2
const PRIVACY_URL := "https://yswdqz.github.io/adarkroom-cn/privacy.html"
const PLUGIN_NAME := "TapTapCompliancePlugin"

var _backdrop: ColorRect
var _card: PanelContainer
var _title_lbl: Label
var _scroll: ScrollContainer
var _body_box: VBoxContainer
var _btn_box: VBoxContainer

var _plugin: Object = null
var _plugin_connected: bool = false
var _standalone_privacy_open: bool = false
var _subview_privacy_open: bool = false
var _last_card_mode: String = "" # "privacy" | "auth" | "retry" | "restricted" | "switch"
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
	_card.custom_minimum_size = Vector2(460, 0)
	center.add_child(_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	_card.add_child(vbox)

	_title_lbl = Label.new()
	_title_lbl.add_theme_font_size_override("font_size", 21)
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_title_lbl)

	vbox.add_child(HSeparator.new())

	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(0, 220)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(_scroll)

	_body_box = VBoxContainer.new()
	_body_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_box.add_theme_constant_override("separation", 8)
	_scroll.add_child(_body_box)

	_btn_box = VBoxContainer.new()
	_btn_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_box.add_theme_constant_override("separation", 8)
	vbox.add_child(_btn_box)

func apply_theme(dark: bool) -> void:
	var c := ThemeMgr.colors(dark)
	_backdrop.color = c["backdrop"]
	_card.add_theme_stylebox_override("panel", ThemeMgr.make_box(c["panel_bg"], c["border"], 2, 3, 18, 16))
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
			_show_retry_card("防沉迷提示", message + "\n\n您的当前游戏进度已保存在本机。", true)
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

func _clear_card() -> void:
	ThemeMgr.clear_children(_body_box)
	ThemeMgr.clear_children(_btn_box)
	_scroll.scroll_vertical = 0

func _adjust_card_width(scroll_h: float) -> void:
	var vp := get_viewport_rect().size
	var w := clampf(vp.x - 40.0, 300.0, 490.0)
	_card.custom_minimum_size = Vector2(w, 0)
	_scroll.custom_minimum_size = Vector2(0, scroll_h)

func _add_paragraph(txt: String, font_size: int = 15, muted: bool = false) -> void:
	var lbl := Label.new()
	lbl.text = txt
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", font_size)
	if muted:
		var c := ThemeMgr.colors(GameState.dark_mode)
		lbl.add_theme_color_override("font_color", c["muted"])
	_body_box.add_child(lbl)

func _add_btn(txt: String, cb: Callable, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(0, 46)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 16)
	if primary:
		ThemeMgr.style_inverted_button(b, GameState.dark_mode, 12, 8, 3)
	else:
		var c := ThemeMgr.colors(GameState.dark_mode)
		ThemeMgr.style_normal_button(b, GameState.dark_mode, c["border"], 12, 8, 3)
	b.pressed.connect(cb)
	_btn_box.add_child(b)
	return b

func _show_privacy_consent_card() -> void:
	_last_card_mode = "privacy"
	_adjust_card_width(250.0)
	_clear_card()
	_title_lbl.text = "隐私政策提示"

	_add_paragraph("欢迎游玩《A DARK ROOM》。进入游戏前，请仔细阅读并同意《隐私政策》。")
	_add_paragraph("本游戏免费、无广告、无内购，存档仅保存在本机。为完成 TapTap 账号登录、实名认证、未成年人防沉迷核验及安全风控，经您点击「同意并继续」后，本应用及集成的 TapTap SDK（TapSDK）将使用基础网络权限，收集并读取设备标识信息（包括 OAID、Android ID / AndroidID）、设备型号与系统参数及网络状态。", 14)
	_add_paragraph("在您点击「同意并继续」前，不会发起任何联网或信息收集。", 13, true)

	_add_btn("同意并继续", func() -> void:
		_save_privacy_accepted()
		_begin_auth()
	, true)
	_add_btn("查看完整《隐私政策》", func() -> void:
		_subview_privacy_open = true
		_render_full_privacy_policy(false)
	)
	_add_btn("不同意并退出", func() -> void:
		_quit_app()
	)

func _show_authenticating_card(msg: String) -> void:
	_last_card_mode = "auth"
	_last_message = msg
	_adjust_card_width(72.0)
	_clear_card()
	_title_lbl.text = "A DARK ROOM"
	_add_paragraph(msg, 16)

func _show_retry_card(title: String, msg: String, switch_mode: bool) -> void:
	_last_card_mode = "restricted" if switch_mode else "retry"
	_last_title = title
	_last_message = msg
	_adjust_card_width(110.0)
	_clear_card()
	_title_lbl.text = title
	_add_paragraph(msg, 15)

	if switch_mode:
		_add_btn("切换账号登录", func() -> void:
			request_switch_account()
		, true)
	else:
		_add_btn("重新登录", func() -> void:
			_begin_auth()
		, true)
	_add_btn("退出游戏", func() -> void:
		_quit_app()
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

func _render_full_privacy_policy(standalone: bool) -> void:
	var vp := get_viewport_rect().size
	_adjust_card_width(clampf(vp.y * 0.48, 260.0, 420.0))
	_clear_card()
	_title_lbl.text = "《A DARK ROOM》隐私政策"

	_add_paragraph("开发者：斩月工作室｜包名：com.adarkroom.godot.cn\n更新与生效日期：2026 年 12 月 8 日", 14, true)
	_add_paragraph("一、个人信息收集的目的、方式与范围\n本应用为免费单机文字游戏，无广告、无内购，不设开发者自建服务器，游戏进度与设置仅保存在您的设备本地。\n• 收集目的：为依法落实国家未成年人网络游戏实名认证与防沉迷要求，完成 TapTap 账号登录、实名与防沉迷核验、接口安全校验与风控。\n• 收集方式：仅在您首次启动并明确点击「同意并继续」后，由本应用及所集成的 TapTap SDK（TapSDK）自动采集并通过加密网络传输至 TapTap 合规服务。\n• 收集范围：OAID（开放匿名设备标识符）、Android ID（AndroidID）、基础设备与系统参数（设备厂商、型号、操作系统版本、屏幕与硬件参数）、网络状态信息、TapTap 匿名账号标识（openId/unionId）及防沉迷核验状态。我们不收集、不存储您的真实姓名或身份证件信息。")
	_add_paragraph("二、系统权限说明\n本应用仅申请基础网络权限（INTERNET 访问网络、ACCESS_NETWORK_STATE 查看网络状态），仅用于在您同意本政策后完成 TapTap 登录与实名防沉迷核验。")
	_add_paragraph("三、第三方 SDK 共享与收集使用规则\n• SDK 名称：TapTap SDK（TapSDK，含 tap-core、tap-login、tap-compliance）\n• 提供方：易玩（上海）网络科技有限公司\n• 收集目的：TapTap 账号授权登录、实名认证、未成年人防沉迷时段与时长管理、接口安全校验及风控\n• 收集方式：经您明示同意本隐私政策后，由 SDK 自动采集并通过加密网络传输\n• 收集信息范围：OAID（开放匿名设备标识符）、Android ID（AndroidID）、设备型号与操作系统版本、CPU/内存/屏幕等基础设备参数、网络状态信息、TapTap 客户端安装状态、TapTap 匿名账号标识（openId/unionId）及防沉迷核验结果\n• 隐私政策：https://www.taptap.cn/doc/privacy-policy")
	_add_paragraph("四、数据删除与未成年人保护\n本应用适龄提示为 12+，严格执行国家防沉迷规定。您可随时在「更多」中清空进度、切换账号或查阅本政策；在系统设置中清除应用数据或卸载即可删除全部本地数据。")
	_add_paragraph("五、联系我们\n开发者：斩月工作室｜联系邮箱：yswdqz@gmail.com", 14, true)

	if standalone:
		_add_btn("关闭", func() -> void:
			_standalone_privacy_open = false
			visible = false
		, true)
	else:
		_add_btn("返回", func() -> void:
			_subview_privacy_open = false
			_restore_last_gate_card()
		, true)

func _quit_app() -> void:
	GameState.save_game()
	shutdown_sdk()
	get_tree().quit()
