-- Armlet Pro v1.0.0 for Umbrella API v2.0
-- Menu path: Miscellaneous -> In Game -> Armlet Pro
-- Frame-0 Pipelined Armlet Abuse, Dynamic Auto-Threshold, Projectile/Melee/Spell/DoT Tick-Sync,
-- Anti-Ice-Blast & Anti-Axe Protection, Smart Combat Auto-ON/OFF, Draggable Status HUD & Live GitHub Updater

local qLocalization = (function()
	local lib = {}

	local state = {
		lang = (Menu and type(Menu.Find) == "function") and Menu.Find("SettingsHidden", "", "", "", "Main", "Language") or nil,
		instances = {},
	}

	local setters = {
		ToolTip = "tooltip",
	}

	local helpers = {}

	function helpers.resolve(root, path)
		for key in path:gmatch("[^.]+") do
			if type(root) ~= "table" then
				return nil
			end
			root = root[key]
		end
		return root
	end

	function helpers.is_object(value)
		return type(value) == "table" or type(value) == "userdata"
	end

	function helpers.has_method(object, name)
		return helpers.is_object(object) and type(object[name]) == "function"
	end

	function helpers.is_menu_object(value)
		return helpers.has_method(value, "Name") and helpers.has_method(value, "Type")
	end

	function helpers.is_list(value)
		if type(value) ~= "table" or #value == 0 then
			return false
		end
		for i = 1, #value do
			if type(value[i]) ~= "string" then
				return false
			end
		end
		return true
	end

	function helpers.is_indexed_list(object)
		return helpers.has_method(object, "List") and not helpers.has_method(object, "ListEnabled")
	end

	function lib.new(translations)
		local languages = {}
		if state.lang and type(state.lang.List) == "function" then
			for i, name in ipairs(state.lang:List() or {}) do
				local code = name:match("%a+")
				if code and translations[code] then
					languages[i - 1] = code
				end
			end
		end

		local localization = {
			translations = translations,
			languages = languages,
			objects = {},
		}

		local methods = {}

		function methods.get_language(language_index)
			if language_index == nil and state.lang and type(state.lang.Get) == "function" then
				language_index = state.lang:Get()
			end
			if language_index ~= nil and localization.languages[language_index] then
				return localization.languages[language_index]
			end
			if Steam and type(Steam.GetGameLanguage) == "function" then
				local gl = Steam.GetGameLanguage()
				if type(gl) == "string" and gl:lower():find("rus", 1, true) and translations.ru then
					return "ru"
				end
			end
			return "en"
		end

		function methods.localize(path, language_index)
			if type(path) ~= "string" then
				return path
			end
			local language = methods.get_language(language_index)
			return helpers.resolve(localization.translations[language], path)
				or helpers.resolve(localization.translations.en, path)
				or path
		end

		function methods.has(path)
			if type(path) ~= "string" then
				return false
			end
			return helpers.resolve(localization.translations.en, path) ~= nil
				or helpers.resolve(localization.translations[methods.get_language()], path) ~= nil
		end

		function methods.localize_items(items, language_index)
			local result, localized = {}, false
			for i = 1, #items do
				local value = items[i]
				if methods.has(value) then
					result[i] = methods.localize(value, language_index)
					localized = true
				else
					result[i] = value
				end
			end
			return result, localized
		end

		function methods.apply(object, kind, path, language_index)
			if kind == "label" then
				object:ForceLocalization(methods.localize(path, language_index))
			elseif kind == "tooltip" then
				object:ToolTip(methods.localize(path, language_index))
			elseif kind == "items" then
				local selected = object:Get()
				object:Update(methods.localize_items(path, language_index))
				object:Set(selected)
			end
		end

		function methods.track(object, kind, path, apply_now)
			local entry = localization.objects[object]
			if not entry then
				entry = {}
				localization.objects[object] = entry
			end
			entry[kind] = path
			if apply_now then
				methods.apply(object, kind, path)
			end
		end

		function methods.register(object, path)
			if not methods.has(path) or not helpers.has_method(object, "ForceLocalization") then
				return
			end
			methods.track(object, "label", path, true)
		end

		function methods.update(language_index)
			for object, entries in pairs(localization.objects) do
				for kind, path in pairs(entries) do
					methods.apply(object, kind, path, language_index)
				end
			end
		end

		function methods.wrap(target, is_instance)
			if not helpers.is_object(target) then
				return target
			end
			local proxy
			proxy = setmetatable({}, {
				__index = function(_, key)
					local value = target[key]
					if type(value) ~= "function" then
						return value
					end
					return function(...)
						local args = table.pack(...)
						if is_instance and args[1] == proxy then
							table.remove(args, 1)
							args.n = args.n - 1
						end
						if key == "Switch" and args.n < 2 then
							args[2] = false
							args.n = 2
						end
						local label_path, list_items
						if setters[key] then
							if methods.has(args[1]) then
								methods.track(target, setters[key], args[1], false)
								args[1] = methods.localize(args[1])
							end
						else
							local label_idx = is_instance and 1 or args.n
							if methods.has(args[label_idx]) then
								label_path = args[label_idx]
							end
							local items_idx
							if key == "Combo" then
								items_idx = 2
							elseif key == "Update" and helpers.is_indexed_list(target) then
								items_idx = 1
							end
							if items_idx and helpers.is_list(args[items_idx]) then
								local localized_items, ok = methods.localize_items(args[items_idx])
								if ok then
									list_items = args[items_idx]
									args[items_idx] = localized_items
								end
							end
						end
						local res
						if is_instance then
							res = table.pack(value(target, table.unpack(args, 1, args.n)))
						else
							res = table.pack(value(table.unpack(args, 1, args.n)))
						end
						for i = 1, res.n do
							local item = res[i]
							if helpers.is_menu_object(item) then
								if label_path then
									methods.register(item, label_path)
								end
								if list_items then
									methods.track(item, "items", list_items, false)
									list_items = nil
								end
								res[i] = methods.wrap(item, true)
							end
						end
						if list_items then
							methods.track(target, "items", list_items, false)
						end
						return table.unpack(res, 1, res.n)
					end
				end,
				__newindex = function(_, key, value)
					target[key] = value
				end,
			})
			return proxy
		end

		state.instances[methods] = true

		return {
			GetLanguage = methods.get_language,
			Get = methods.localize,
			Localize = methods.localize,
			Update = methods.update,
			Register = methods.register,
			Wrap = methods.wrap,
			WrapLibrary = function(library)
				return methods.wrap(library, false)
			end,
		}
	end

	if state.lang and type(state.lang.SetCallback) == "function" then
		state.lang:SetCallback(function(widget)
			local idx = widget:Get()
			for inst in pairs(state.instances) do
				inst.update(idx)
			end
		end, true)
	end

	return lib
end)()

local loc = qLocalization.new({
	en = {
		arp_tab_main = "Main",
		arp_tab_visuals = "Visuals",
		arp_tab_extra = "Extra",

		arp_grp_core = "Armlet Abuse",
		arp_grp_thresh = "HP Threshold & Prediction",
		arp_grp_combat = "Combat & Smart Toggle",
		arp_grp_safety = "Special Protections",
		arp_grp_hud = "Status HUD",
		arp_grp_updates = "Updates",
		arp_grp_debug = "Debug",

		arp_enable = "Enable Armlet Pro",
		arp_enable_tip = "Master switch for the standalone Armlet Pro abuser (disable built-in Armlet Abuse to avoid conflicts!).",
		arp_pipeline = "1-Tick Pipelined Toggle (33ms)",
		arp_pipeline_tip = "Sends OFF and ON 1 server tick (33ms) apart instead of waiting a full ping round-trip. Huge survival boost at 40-120ms ping!",
		arp_manual_key = "Safe Toggle Hotkey",
		arp_manual_key_tip = "One-tap smart Armlet toggle synced cleanly to DoT ticks & incoming projectiles.",
		arp_bind_manual = "Armlet Pro: Safe Toggle",
		arp_dot_sync = "DoT Tick-Sync (Veno / Radiance / Rot)",
		arp_dot_sync_tip = "Tracks exact DoT damage intervals and toggles right AFTER a DoT tick lands so you get maximum safe time before the next tick.",
		arp_proj_sync = "Smart Projectile & Tower Timing",
		arp_proj_sync_tip = "Calculates exact hit time of tower shots, ranged attacks & spell projectiles. If you survive the hit, toggles right AFTER impact; if lethal, toggles early!",
		arp_melee_sync = "Melee Swing & Cast Awareness",
		arp_melee_sync_tip = "Detects enemy melee swings, Roshan hits and dangerous nuke cast animations.",

		arp_auto_thr = "Dynamic Auto-Threshold",
		arp_auto_thr_tip = "Automatically calculates safe HP threshold from real mitigated damage of nearby enemies, towers, illusions & creeps.",
		arp_min_thr = "Min HP Threshold",
		arp_min_thr_tip = "Minimum HP threshold when danger is low (also used as manual threshold when Auto-Threshold is OFF).",
		arp_max_thr = "Max HP Threshold",
		arp_max_thr_tip = "Upper cap for dynamic HP threshold.",
		arp_margin = "Safety Margin (+HP)",
		arp_margin_tip = "Extra HP buffer added on top of predicted burst damage.",
		arp_radius = "Threat Scan Radius",
		arp_radius_tip = "Radius around your hero to scan enemy heroes, towers, illusions and creeps.",
		arp_hold_time = "Threshold Decay Delay (ms)",
		arp_hold_time_tip = "How long danger must stay low before the dynamic threshold lowers smoothly.",

		arp_auto_on_atk = "Auto-ON When Attacking Heroes",
		arp_auto_on_atk_tip = "Automatically turns Armlet ON when you start attacking an enemy hero (free +75 DMG / +25 AS / +25 STR).",
		arp_auto_on_obj = "Auto-ON vs Roshan / Towers",
		arp_auto_on_obj_tip = "Automatically turns Armlet ON when hitting Roshan or enemy buildings.",
		arp_auto_off_safe = "Auto-OFF Out of Combat",
		arp_auto_off_safe_tip = "Automatically turns Armlet OFF when completely safe (no enemies, projectiles, or DoTs) to stop HP drain.",
		arp_auto_off_delay = "Out-of-Combat Delay (s)",
		arp_auto_off_delay_tip = "Seconds of zero danger before turning Armlet OFF automatically.",
		arp_auto_off_hp = "Only Auto-OFF Below HP%",
		arp_auto_off_hp_tip = "Turn Armlet OFF out of combat only when HP% is below this value (100% = always turn OFF when safe).",

		arp_anti_aa = "Anti-Ice Blast Protection (AA)",
		arp_anti_aa_tip = "NEVER toggles Armlet OFF during Ancient Apparition Ice Blast (since HP cannot be restored and toggling OFF causes instant shatter!).",
		arp_anti_axe = "Anti-Culling Blade Protection (Axe)",
		arp_anti_axe_tip = "Automatically raises HP threshold above Axe's exact Culling Blade kill threshold when Axe is nearby.",
		arp_huskar_mode = "Huskar Berserker Mode",
		arp_huskar_mode_tip = "Lowers minimum safe threshold on Huskar so you keep maximum Berserker's Blood attack speed & magic resistance while still surviving.",
		arp_allow_channel = "Toggle During Channel / TP",
		arp_allow_channel_tip = "Armlet toggle does NOT cancel TP or channeling in Dota 2 — keep ON to survive lethal damage while teleporting!",
		arp_disable_builtin = "Warn if Built-in Armlet Abuse is ON",
		arp_disable_builtin_tip = "Shows a warning on HUD if Umbrella's built-in Armlet Abuse is also active (both enabled causes double-toggles!).",

		arp_hud_enable = "Show Status HUD Pill",
		arp_hud_enable_tip = "Draggable compact status pill showing Armlet state, live HP threshold, survival chance & top threats.",
		arp_hud_scale = "HUD Scale %",
		arp_hud_scale_tip = "Scale of the draggable status HUD pill.",
		arp_hud_compact = "Compact Mode",
		arp_hud_compact_tip = "Minimal pill with only HP threshold & survival chance.",
		arp_hud_threats = "Show Top Threats",
		arp_hud_threats_tip = "Lists nearby enemies/towers and their exact mitigated hit damage.",
		arp_hud_world = "Show HP Threshold Indicator on Hero",
		arp_hud_world_tip = "Draws a subtle crisp status tag under your hero when Armlet is toggled or in danger.",

		arp_upd_mode = "Update Mode",
		arp_upd_mode_tip = "Ask: shows update card with changelog. Auto: installs silently in main menu. Off: manual check only.",
		arp_upd_mode_ask = "Ask",
		arp_upd_mode_auto = "Auto",
		arp_upd_mode_off = "Off",
		arp_upd_check = "Check for Updates",
		arp_upd_changelog = "What's New",
		arp_upd_status_lbl = "v1.0.0",
		arp_debug = "Debug Log",
		arp_debug_tip = "Print toggle triggers, DoT syncs, and projectile timings to Umbrella console.",

		arp_ui_state_on = "ON",
		arp_ui_state_off = "OFF",
		arp_ui_state_ramp = "RAMP",
		arp_ui_state_aa = "ICE BLAST",
		arp_ui_thr = "THR",
		arp_ui_surv = "SAFE",
		arp_ui_dot = "DoT",
		arp_ui_proj = "PROJ",
		arp_ui_builtin_warn = "Disable built-in Armlet Abuse!",
		arp_ui_toggled = "ARMLET TOGGLED",
		arp_ui_upd_title = "Armlet Pro Update",
		arp_ui_upd_avail = "Available:",
		arp_ui_upd_btn_install = "Install",
		arp_ui_upd_btn_later = "Later",
		arp_ui_upd_btn_close = "Close",
		arp_ui_upd_checking = "Checking...",
		arp_ui_upd_latest = "Up to date",
		arp_ui_upd_installed = "Updated! Reload scripts.",
		arp_ui_upd_err = "Update failed",
	},
	ru = {
		arp_tab_main = "Основное",
		arp_tab_visuals = "Визуалы",
		arp_tab_extra = "Дополнительно",

		arp_grp_core = "Абуз Армлета",
		arp_grp_thresh = "Порог HP и расчёт урона",
		arp_grp_combat = "Бой и умное включение",
		arp_grp_safety = "Особая защита",
		arp_grp_hud = "HUD-плашка статуса",
		arp_grp_updates = "Обновления",
		arp_grp_debug = "Отладка",

		arp_enable = "Включить Armlet Pro",
		arp_enable_tip = "Главный переключатель автономного абузера Армлета (выключите встроенный Armlet Abuse в Umbrella во избежание конфликтов!).",
		arp_pipeline = "Пайплайн 1-тик (33мс)",
		arp_pipeline_tip = "Отправляет ВЫКЛ и ВКЛ через 1 серверный тик (33мс), не дожидаясь полного пинга туда-обратно. Огромный буст выживаемости при пинге 40–120мс!",
		arp_manual_key = "Клавиша безопасного переключения",
		arp_manual_key_tip = "Одно нажатие — идеальное переключение Армлета с синхронизацией под тики DoT и летящие снаряды.",
		arp_bind_manual = "Armlet Pro: Безопасный абуз",
		arp_dot_sync = "Синхронизация с DoT (Veno / Radiance / Rot)",
		arp_dot_sync_tip = "Замеряет точный интервал тиков периодического урона и переключает Армлет СРАЗУ ПОСЛЕ тика, давая максимум времени до следующего.",
		arp_proj_sync = "Умный тайминг снарядов и вышек",
		arp_proj_sync_tip = "Считает точное время прилёта тычек вышки, дальников и направленных скиллов. Если переживаешь удар — переключит сразу ПОСЛЕ; если смертельно — заранее!",
		arp_melee_sync = "Учёт мили-замахов и кастов",
		arp_melee_sync_tip = "Видит замахи мили-героев, Рошана и опасные касты (Laguna, Finger, Scythe и др.).",

		arp_auto_thr = "Динамический авто-порог HP",
		arp_auto_thr_tip = "Сам рассчитывает безопасный порог HP по реальному урону (с учётом твоей брони и маг. резиста) от врагов, вышек, иллюзий и крипов рядом.",
		arp_min_thr = "Мин. порог HP",
		arp_min_thr_tip = "Минимальный порог HP при низкой угрозе (также работает как ручной порог, если авто-порог выключен).",
		arp_max_thr = "Макс. порог HP",
		arp_max_thr_tip = "Верхний предел динамического порога HP.",
		arp_margin = "Запас безопасности (+HP)",
		arp_margin_tip = "Дополнительный запас HP поверх рассчитанного урона врагов.",
		arp_radius = "Радиус сканирования угроз",
		arp_radius_tip = "Радиус поиска вражеских героев, вышек, иллюзий и крипов вокруг героя.",
		arp_hold_time = "Задержка снижения порога (мс)",
		arp_hold_time_tip = "Сколько угроза должна быть ниже, прежде чем порог плавно снизится.",

		arp_auto_on_atk = "Авто-ВКЛ при атаке героев",
		arp_auto_on_atk_tip = "Автоматически включает Армлет при атаке вражеского героя (бесплатные +75 урона / +25 AS / +25 силы).",
		arp_auto_on_obj = "Авто-ВКЛ на Рошана / Вышки",
		arp_auto_on_obj_tip = "Автоматически включает Армлет при атаке Рошана или вражеских строений.",
		arp_auto_off_safe = "Авто-ВЫКЛ вне боя",
		arp_auto_off_safe_tip = "Автоматически выключает Армлет, когда вокруг нет врагов, снарядов и DoT, чтобы не терять HP.",
		arp_auto_off_delay = "Задержка выключения (сек)",
		arp_auto_off_delay_tip = "Сколько секунд полной безопасности ждать перед авто-выключением Армлета.",
		arp_auto_off_hp = "Авто-ВЫКЛ только ниже HP%",
		arp_auto_off_hp_tip = "Выключать Армлет вне боя только если HP% ниже этого значения (100% = выключать всегда, когда безопасно).",

		arp_anti_aa = "Защита от ульты AA (Ice Blast)",
		arp_anti_aa_tip = "НИКОГДА не выключает Армлет под Ice Blast (т.к. HP не восстанавливается и выключение мгновенно убьёт!).",
		arp_anti_axe = "Защита от ульты Axe (Culling Blade)",
		arp_anti_axe_tip = "Автоматически поднимает порог HP выше точного порога казни Axe, когда Axe рядом.",
		arp_huskar_mode = "Режим Huskar (Берсерк)",
		arp_huskar_mode_tip = "Снижает минимальный порог на Huskar для максимальной скорости атаки и маг. резиста без лишнего риска.",
		arp_allow_channel = "Переключать во время TP / ченнелинга",
		arp_allow_channel_tip = "Переключение Армлета в Dota 2 НЕ сбивает TP и ченнелинг — оставьте включённым, чтобы выживать на TP!",
		arp_disable_builtin = "Предупреждать о встроенном Armlet Abuse",
		arp_disable_builtin_tip = "Показывает предупреждение на плашке, если включён встроенный Armlet Abuse в Umbrella (вместе они будут конфликтовать!).",

		arp_hud_enable = "Показывать HUD-плашку статуса",
		arp_hud_enable_tip = "Перетаскиваемая мышью компактная плашка: статус Армлета, порог HP, шанс выжить и главные угрозы.",
		arp_hud_scale = "Масштаб HUD %",
		arp_hud_scale_tip = "Масштаб перетаскиваемой HUD-плашки.",
		arp_hud_compact = "Компактный режим",
		arp_hud_compact_tip = "Минимальная плашка: только порог HP и шанс выжить.",
		arp_hud_threats = "Показывать урон врагов",
		arp_hud_threats_tip = "Показывает ближайших врагов/вышки и их реальный урон по тебе с учётом брони.",
		arp_hud_world = "Индикатор под героем",
		arp_hud_world_tip = "Показывает аккуратный индикатор переключения/опасности под героем.",

		arp_upd_mode = "Режим обновлений",
		arp_upd_mode_tip = "Спрашивать: карточка обновления со списком изменений. Авто: тихая установка в главном меню. Выкл: только вручную.",
		arp_upd_mode_ask = "Спрашивать",
		arp_upd_mode_auto = "Авто",
		arp_upd_mode_off = "Выкл",
		arp_upd_check = "Проверить обновления",
		arp_upd_changelog = "Что нового",
		arp_upd_status_lbl = "v1.0.0",
		arp_debug = "Лог отладки",
		arp_debug_tip = "Выводить триггеры абуза, синхронизацию DoT и расчёт снарядов в консоль Umbrella.",

		arp_ui_state_on = "ВКЛ",
		arp_ui_state_off = "ВЫКЛ",
		arp_ui_state_ramp = "НАБОР",
		arp_ui_state_aa = "ICE BLAST",
		arp_ui_thr = "ПОРОГ",
		arp_ui_surv = "ШАНС",
		arp_ui_dot = "DoT",
		arp_ui_proj = "СНАРЯД",
		arp_ui_builtin_warn = "Выключите встроенный Armlet Abuse!",
		arp_ui_toggled = "АРМЛЕТ ПЕРЕКЛЮЧЁН",
		arp_ui_upd_title = "Обновление Armlet Pro",
		arp_ui_upd_avail = "Доступна:",
		arp_ui_upd_btn_install = "Установить",
		arp_ui_upd_btn_later = "Позже",
		arp_ui_upd_btn_close = "Закрыть",
		arp_ui_upd_checking = "Проверка...",
		arp_ui_upd_latest = "Актуальная версия",
		arp_ui_upd_installed = "Обновлено! Перезагрузите скрипты.",
		arp_ui_upd_err = "Ошибка обновления",
	},
})

local UI = loc.WrapLibrary(Menu)
local L = loc.Get

-- ============================================================================
-- Constants & Knowledge Base
-- ============================================================================
local K = {
	ORDER_ID = "armlet_pro_toggle",
	DB_KEY = "armlet_pro",
	VERSION = "v1.0.0",
	UPD_HEAD_API = "https://api.github.com/repos/ro33-it/armlet-pro/git/ref/heads/main",
	UPD_MIRRORS = {
		{ name = "GitHub Raw", base = "https://raw.githubusercontent.com/ro33-it/armlet-pro/", bust = true },
		{ name = "jsDelivr GCore", base = "https://gcore.jsdelivr.net/gh/ro33-it/armlet-pro@", bust = false },
		{ name = "jsDelivr Fastly", base = "https://fastly.jsdelivr.net/gh/ro33-it/armlet-pro@", bust = false },
		{ name = "jsDelivr CDN", base = "https://cdn.jsdelivr.net/gh/ro33-it/armlet-pro@", bust = false },
	},
	UPD_FILE = "armlet_pro.lua",
	UPD_MIN_BYTES = 10000,
	UPD_CHECK_SEC = 300,
	CHANGELOG = {
		ru = {
			"Релиз Armlet Pro v1.0.0: пайплайн-переключение за 1 тик (33мс независимо от пинга), динамический авто-порог HP с расчётом реального урона через броню/резист, синхронизация с тиками DoT (Venomancer, Radiance, Rot, Viper и др.), умный тайминг вышек и снарядов (переключение сразу ПОСЛЕ несмертельного хита или ДО смертельного), защита от AA Ice Blast и Axe Culling Blade, режим Huskar, авто-ВКЛ в бою / авто-ВЫКЛ вне боя и перетаскиваемая HUD-плашка!",
		},
		en = {
			"Armlet Pro v1.0.0 release: 1-tick pipelined toggling (33ms gap regardless of ping), dynamic auto HP threshold with real armor/magic-resist damage calculation, DoT tick-sync (Venomancer, Radiance, Rot, Viper, etc.), smart tower & projectile timing (toggles right AFTER survivable hits or BEFORE lethal ones), Anti-AA Ice Blast & Anti-Axe Culling Blade protection, Huskar mode, combat Auto-ON / safe Auto-OFF, and draggable status HUD pill!",
		},
	},
	CHANGELOG_HISTORY = {
		{
			ver = "v1.0.0",
			ru = {
				"Релиз Armlet Pro v1.0.0: пайплайн-переключение за 1 тик (33мс независимо от пинга), динамический авто-порог HP с расчётом реального урона через броню/резист, синхронизация с тиками DoT (Venomancer, Radiance, Rot, Viper и др.), умный тайминг вышек и снарядов, защита от AA Ice Blast и Axe Culling Blade, режим Huskar, авто-ВКЛ в бою / авто-ВЫКЛ вне боя и HUD-плашка.",
			},
			en = {
				"Armlet Pro v1.0.0 release: 1-tick pipelined toggling (33ms gap regardless of ping), dynamic auto HP threshold with real armor/magic-resist damage calculation, DoT tick-sync, smart tower & projectile timing, Anti-AA Ice Blast & Anti-Axe Culling Blade protection, Huskar mode, combat Auto-ON / safe Auto-OFF, and draggable status HUD pill.",
			},
		},
	},

	ITEM_NAME = "item_armlet",
	MOD_ARMLET = "modifier_item_armlet_unholy_strength",
	ICON_ARMLET = "panorama/images/items/armlet_png.vtex_c",
	TICK_SEC = 0.034, -- 1 Dota 2 server tick (30Hz = 33.33ms)
	RAMP_TIME = 0.60,

	-- Modifiers that block HP restoration or cause shatter on Armlet OFF
	ANTI_TOGGLE_OFF_MODS = {
		modifier_ice_blast = true,
	},

	-- Known damaging DoT modifiers with approximate tick interval (seconds)
	DOT_MODS = {
		modifier_venomancer_venomous_gale = 3.0,
		modifier_venomancer_poison_sting = 1.0,
		modifier_venomancer_poison_sting_ward = 1.0,
		modifier_venomancer_noxious_plague_primary = 1.0,
		modifier_venomancer_noxious_plague_secondary = 1.0,
		modifier_viper_poison_attack_slow = 1.0,
		modifier_viper_corrosive_skin_slow = 1.0,
		modifier_viper_viper_strike_slow = 1.0,
		modifier_viper_nethertoxin = 0.5,
		modifier_huskar_burning_spear_debuff = 1.0,
		modifier_queenofpain_shadow_strike = 3.0,
		modifier_pudge_rot = 0.2,
		modifier_item_radiance_debuff = 1.0,
		modifier_item_urn_damage = 1.0,
		modifier_item_spirit_vessel_damage = 1.0,
		modifier_item_orb_of_venom_slow = 1.0,
		modifier_doom_bringer_doom = 1.0,
		modifier_doom_bringer_infernal_blade_burn = 1.0,
		modifier_axe_battle_hunger = 1.0,
		modifier_dazzle_poison_touch = 1.0,
		modifier_jakiro_dual_breath_burn = 0.5,
		modifier_jakiro_liquid_fire_burn = 0.5,
		modifier_jakiro_macropyre_burn = 0.5,
		modifier_batrider_firefly = 0.5,
		modifier_batrider_flamebreak_damage = 1.0,
		modifier_ogre_magi_ignite = 1.0,
		modifier_warlock_shadow_word = 1.0,
		modifier_dark_seer_ion_shell = 0.25,
		modifier_phoenix_icarus_dive_burn = 1.0,
		modifier_phoenix_fire_spirit_burn = 1.0,
		modifier_silencer_curse_of_the_silent = 1.0,
		modifier_sandking_caustic_finale_orb = 1.0,
		modifier_sand_king_sand_storm = 0.5,
		modifier_leshrac_pulse_nova = 1.0,
		modifier_leshrac_diabolic_edict = 0.25,
		modifier_ember_spirit_flame_guard = 0.2,
		modifier_alchemist_acid_spray = 1.0,
		modifier_ancient_apparition_cold_feet = 1.0,
		modifier_bloodseeker_rupture = 0.25,
		modifier_enigma_malefice = 2.0,
		modifier_invoker_ice_wall_slow_debuff = 0.5,
		modifier_kunkka_torrent = 0.2,
		modifier_lich_frost_shield = 1.0,
		modifier_luna_eclipse = 0.6,
		modifier_necrolyte_heartstopper_aura_effect = 0.2,
		modifier_razor_eye_of_the_storm = 0.5,
		modifier_slark_dark_pact_pulses = 0.1,
		modifier_snapfire_mortimer_kisses_burn = 0.5,
		modifier_spectre_desolate = 1.0,
		modifier_witch_doctor_maledict = 1.0,
		modifier_zuus_arc_lightning = 0.5,
	},

	-- Delayed burst debuffs (damage lands when modifier expires!)
	DELAYED_NUKE_MODS = {
		modifier_lina_laguna_blade = { dmg = 750, kind = "magic" },
		modifier_lion_finger_of_death = { dmg = 800, kind = "magic" },
		modifier_necrolyte_reapers_scythe = { dmg = 900, kind = "magic" },
		modifier_sniper_assassinate = { dmg = 600, kind = "magic" },
		modifier_oracle_false_promise = { dmg = 600, kind = "magic" },
		modifier_grimstroke_spirit_walk_buff = { dmg = 350, kind = "magic" },
		modifier_kunkka_ghost_ship_damage_delay = { dmg = 400, kind = "pure" },
	},

	-- Dangerous enemy cast-phase abilities (castpoint -> damage)
	DANGEROUS_CASTS = {
		lina_laguna_blade = { range = 700, dmg_key = "damage", kind = "magic", base = 650 },
		lion_finger_of_death = { range = 950, dmg_key = "damage", kind = "magic", base = 650 },
		zuus_lightning_bolt = { range = 850, dmg_key = "damage", kind = "magic", base = 325 },
		zuus_thundergods_wrath = { range = 99999, dmg_key = "damage", kind = "magic", base = 425 },
		axe_culling_blade = { range = 300, dmg_key = "damage", kind = "pure", base = 350 },
		necrolyte_reapers_scythe = { range = 650, dmg_key = "damage_per_health", kind = "magic", base = 500 },
		queenofpain_sonic_wave = { range = 1050, dmg_key = "damage", kind = "pure", base = 450 },
		tinker_laser = { range = 750, dmg_key = "laser_damage", kind = "pure", base = 300 },
		skywrath_mage_arcane_bolt = { range = 900, dmg_key = "bolt_damage", kind = "magic", base = 220 },
		puck_waning_rift = { range = 650, dmg_key = "damage", kind = "magic", base = 280 },
		earthshaker_fissure = { range = 1400, dmg_key = "fissure_damage", kind = "magic", base = 260 },
		sven_storm_bolt = { range = 700, dmg_key = "bolt_damage", kind = "magic", base = 320 },
		phantom_assassin_stifling_dagger = { range = 1250, dmg_key = "base_damage", kind = "phys", base = 240 },
		tiny_avalanche = { range = 700, dmg_key = "avalanche_damage", kind = "magic", base = 300 },
		tiny_toss = { range = 1200, dmg_key = "toss_damage", kind = "magic", base = 320 },
		centaur_double_edge = { range = 300, dmg_key = "edge_damage", kind = "magic", base = 360 },
		invoker_sun_strike = { range = 99999, dmg_key = "damage", kind = "pure", base = 475 },
		leshrac_split_earth = { range = 850, dmg_key = "damage", kind = "magic", base = 300 },
		nyx_assassin_impale = { range = 800, dmg_key = "impale_damage", kind = "magic", base = 280 },
		nyx_assassin_mind_flare = { range = 800, dmg_key = "base_damage", kind = "magic", base = 320 },
		sandking_burrowstrike = { range = 750, dmg_key = "damage", kind = "magic", base = 280 },
		shadow_fiend_shadowraze1 = { range = 450, dmg_key = "shadowraze_damage", kind = "magic", base = 300 },
		shadow_fiend_shadowraze2 = { range = 700, dmg_key = "shadowraze_damage", kind = "magic", base = 300 },
		shadow_fiend_shadowraze3 = { range = 950, dmg_key = "shadowraze_damage", kind = "magic", base = 300 },
		nevermore_shadowraze1 = { range = 450, dmg_key = "shadowraze_damage", kind = "magic", base = 300 },
		nevermore_shadowraze2 = { range = 700, dmg_key = "shadowraze_damage", kind = "magic", base = 300 },
		nevermore_shadowraze3 = { range = 950, dmg_key = "shadowraze_damage", kind = "magic", base = 300 },
	},

	-- Targeted spell projectile base estimates
	PROJ_SPELL_DMG = {
		sven_storm_bolt = { dmg = 300, kind = "magic" },
		vengefulspirit_magic_missile = { dmg = 280, kind = "magic" },
		skeleton_king_hellfire_blast = { dmg = 260, kind = "magic" },
		chaos_knight_chaos_bolt = { dmg = 300, kind = "magic" },
		skywrath_mage_arcane_bolt = { dmg = 240, kind = "magic" },
		tinker_heat_seeking_missile = { dmg = 320, kind = "magic" },
		bounty_hunter_shuriken_toss = { dmg = 320, kind = "magic" },
		lich_frost_nova = { dmg = 300, kind = "magic" },
		lich_chain_frost = { dmg = 400, kind = "magic" },
		sniper_assassinate = { dmg = 550, kind = "magic" },
		phantom_assassin_stifling_dagger = { dmg = 260, kind = "phys" },
		oracle_purifying_flames = { dmg = 360, kind = "magic" },
		rubick_fade_bolt = { dmg = 280, kind = "magic" },
		ogre_magi_fireblast = { dmg = 280, kind = "magic" },
		medusa_mystic_snake = { dmg = 280, kind = "magic" },
		dagon = { dmg = 600, kind = "magic" },
		ethereal_blade = { dmg = 350, kind = "magic" },
	},

	-- Axe Culling Blade thresholds by level
	AXE_DUNK_THR = { 250, 350, 450 },
}

-- ============================================================================
-- Menu Setup (Miscellaneous -> In Game -> Armlet Pro)
-- ============================================================================
local ui = {}

do
	local tab = UI.Create("Miscellaneous", "In Game", "Armlet Pro")
	tab:Icon(K.ICON_ARMLET)

	local page_main = tab:Create("arp_tab_main")
	local page_vis = tab:Create("arp_tab_visuals")
	local page_extra = tab:Create("arp_tab_extra")

	local g_core = page_main:Create("arp_grp_core")
	local g_thr = page_main:Create("arp_grp_thresh")
	local g_combat = page_main:Create("arp_grp_combat")
	local g_safe = page_main:Create("arp_grp_safety")

	ui.enable = g_core:Switch("arp_enable", true, K.ICON_ARMLET)
	ui.enable:ToolTip("arp_enable_tip")

	ui.pipeline = g_core:Switch("arp_pipeline", true, "\u{f0e7}")
	ui.pipeline:ToolTip("arp_pipeline_tip")

	ui.manual_key = g_core:Bind("arp_manual_key", Enum.ButtonCode.KEY_NONE, K.ICON_ARMLET)
	ui.manual_key:ToolTip("arp_manual_key_tip")
	ui.manual_key:Properties(L("arp_bind_manual"))

	ui.dot_sync = g_core:Switch("arp_dot_sync", true, "\u{f714}")
	ui.dot_sync:ToolTip("arp_dot_sync_tip")

	ui.proj_sync = g_core:Switch("arp_proj_sync", true, "\u{f05b}")
	ui.proj_sync:ToolTip("arp_proj_sync_tip")

	ui.melee_sync = g_core:Switch("arp_melee_sync", true, "\u{f6de}")
	ui.melee_sync:ToolTip("arp_melee_sync_tip")

	ui.auto_thr = g_thr:Switch("arp_auto_thr", true, "\u{f201}")
	ui.auto_thr:ToolTip("arp_auto_thr_tip")

	ui.min_thr = g_thr:Slider("arp_min_thr", 120, 450, 220, "%d HP")
	ui.min_thr:Icon("\u{f004}")
	ui.min_thr:ToolTip("arp_min_thr_tip")

	ui.max_thr = g_thr:Slider("arp_max_thr", 250, 750, 500, "%d HP")
	ui.max_thr:Icon("\u{f21e}")
	ui.max_thr:ToolTip("arp_max_thr_tip")

	ui.margin = g_thr:Slider("arp_margin", 20, 220, 75, "+%d HP")
	ui.margin:Icon("\u{f3ed}")
	ui.margin:ToolTip("arp_margin_tip")

	ui.radius = g_thr:Slider("arp_radius", 600, 1500, 1050, "%du")
	ui.radius:Icon("\u{f002}")
	ui.radius:ToolTip("arp_radius_tip")

	ui.hold_ms = g_thr:Slider("arp_hold_time", 400, 3000, 1400, "%d ms")
	ui.hold_ms:Icon("\u{f017}")
	ui.hold_ms:ToolTip("arp_hold_time_tip")

	ui.auto_on_atk = g_combat:Switch("arp_auto_on_atk", true, "\u{f6de}")
	ui.auto_on_atk:ToolTip("arp_auto_on_atk_tip")

	ui.auto_on_obj = g_combat:Switch("arp_auto_on_obj", true, "\u{f6d5}")
	ui.auto_on_obj:ToolTip("arp_auto_on_obj_tip")

	ui.auto_off_safe = g_combat:Switch("arp_auto_off_safe", true, "\u{f011}")
	ui.auto_off_safe:ToolTip("arp_auto_off_safe_tip")

	ui.auto_off_delay = g_combat:Slider("arp_auto_off_delay", 1, 8, 3, "%d s")
	ui.auto_off_delay:Icon("\u{f017}")
	ui.auto_off_delay:ToolTip("arp_auto_off_delay_tip")

	ui.auto_off_hp = g_combat:Slider("arp_auto_off_hp", 20, 100, 85, "%d%%")
	ui.auto_off_hp:Icon("\u{f004}")
	ui.auto_off_hp:ToolTip("arp_auto_off_hp_tip")

	ui.anti_aa = g_safe:Switch("arp_anti_aa", true, "panorama/images/spellicons/ancient_apparition_ice_blast_png.vtex_c")
	ui.anti_aa:ToolTip("arp_anti_aa_tip")

	ui.anti_axe = g_safe:Switch("arp_anti_axe", true, "panorama/images/spellicons/axe_culling_blade_png.vtex_c")
	ui.anti_axe:ToolTip("arp_anti_axe_tip")

	ui.huskar_mode = g_safe:Switch("arp_huskar_mode", true, "panorama/images/heroes/icons/npc_dota_hero_huskar_png.vtex_c")
	ui.huskar_mode:ToolTip("arp_huskar_mode_tip")

	ui.allow_channel = g_safe:Switch("arp_allow_channel", true, "panorama/images/items/tpscroll_png.vtex_c")
	ui.allow_channel:ToolTip("arp_allow_channel_tip")

	ui.warn_builtin = g_safe:Switch("arp_disable_builtin", true, "\u{f071}")
	ui.warn_builtin:ToolTip("arp_disable_builtin_tip")

	-- Visuals tab
	local g_hud = page_vis:Create("arp_grp_hud")
	ui.hud_enable = g_hud:Switch("arp_hud_enable", true, "\u{f06e}")
	ui.hud_enable:ToolTip("arp_hud_enable_tip")

	ui.hud_scale = g_hud:Slider("arp_hud_scale", 70, 150, 100, "%d%%")
	ui.hud_scale:Icon("\u{f31e}")
	ui.hud_scale:ToolTip("arp_hud_scale_tip")

	ui.hud_compact = g_hud:Switch("arp_hud_compact", false, "\u{f066}")
	ui.hud_compact:ToolTip("arp_hud_compact_tip")

	ui.hud_threats = g_hud:Switch("arp_hud_threats", true, "\u{f06d}")
	ui.hud_threats:ToolTip("arp_hud_threats_tip")

	ui.hud_world = g_hud:Switch("arp_hud_world", true, "\u{f140}")
	ui.hud_world:ToolTip("arp_hud_world_tip")

	-- Extra tab
	local g_upd = page_extra:Create("arp_grp_updates")
	ui.upd_mode = g_upd:Combo("arp_upd_mode", { "arp_upd_mode_ask", "arp_upd_mode_auto", "arp_upd_mode_off" }, 0)
	ui.upd_mode:Icon("\u{f019}")
	ui.upd_mode:ToolTip("arp_upd_mode_tip")

	ui.upd_status = g_upd:Label("arp_upd_status_lbl", "\u{f05a}")
	ui.upd_check = g_upd:Button("arp_upd_check", function() end)
	ui.upd_check:Icon("\u{f021}")
	ui.upd_changelog = g_upd:Button("arp_upd_changelog", function() end)
	ui.upd_changelog:Icon("\u{f15c}")

	local g_dbg = page_extra:Create("arp_grp_debug")
	ui.debug = g_dbg:Switch("arp_debug", false, "\u{f188}")
	ui.debug:ToolTip("arp_debug_tip")

	local function refresh_disabled()
		local on = ui.enable:Get()
		local auto_t = on and ui.auto_thr:Get()
		local auto_off = on and ui.auto_off_safe:Get()
		local hud_on = on and ui.hud_enable:Get()
		ui.pipeline:Disabled(not on)
		ui.manual_key:Disabled(not on)
		ui.dot_sync:Disabled(not on)
		ui.proj_sync:Disabled(not on)
		ui.melee_sync:Disabled(not on)
		ui.auto_thr:Disabled(not on)
		ui.min_thr:Disabled(not on)
		ui.max_thr:Disabled(not auto_t)
		ui.margin:Disabled(not auto_t)
		ui.radius:Disabled(not auto_t)
		ui.hold_ms:Disabled(not auto_t)
		ui.auto_on_atk:Disabled(not on)
		ui.auto_on_obj:Disabled(not on)
		ui.auto_off_safe:Disabled(not on)
		ui.auto_off_delay:Disabled(not auto_off)
		ui.auto_off_hp:Disabled(not auto_off)
		ui.anti_aa:Disabled(not on)
		ui.anti_axe:Disabled(not on)
		ui.huskar_mode:Disabled(not on)
		ui.allow_channel:Disabled(not on)
		ui.warn_builtin:Disabled(not on)
		ui.hud_enable:Disabled(not on)
		ui.hud_scale:Disabled(not hud_on)
		ui.hud_compact:Disabled(not hud_on)
		ui.hud_threats:Disabled(not hud_on or ui.hud_compact:Get())
		ui.hud_world:Disabled(not on)
	end
	ui.enable:SetCallback(refresh_disabled)
	ui.auto_thr:SetCallback(refresh_disabled)
	ui.auto_off_safe:SetCallback(refresh_disabled)
	ui.hud_enable:SetCallback(refresh_disabled)
	ui.hud_compact:SetCallback(refresh_disabled)
	refresh_disabled()
end

-- ============================================================================
-- Runtime State
-- ============================================================================
local state = {
	last_game_time = nil,
	last_scan_at = 0,
	last_order_at = 0,
	last_enemy_near = false,
	last_melee_dmg = 0,
	last_melee_eta = math.huge,

	-- Toggle FSM: nil | "need_re_on" | "watchdog_on"
	toggle_fsm = nil,
	toggle_off_at = 0,
	toggle_on_at = 0,
	re_on_due_at = 0,
	watchdog_until = 0,
	ramp_until = 0,
	last_toggle_flash_at = 0,
	last_toggle_reason = "",
	manual_key_was_down = false,
	manual_pending_until = 0,

	-- Combat / Auto-OFF tracking
	last_combat_at = 0,
	last_hp = nil,
	last_hp_time = 0,

	-- DoT tick tracker (auto-learns exact tick interval from live HP drops!)
	dot_active = false,
	dot_fastest_iv = 1.0,
	dot_count = 0,
	last_dot_tick_at = 0,
	dot_measured_iv = 1.0,
	last_damage_at = 0,

	-- Incoming projectile & cast threat pools
	projs = {},
	linear_projs = {},
	cast_threats = {},

	-- Dynamic threshold & HUD telemetry
	dyn_thr = 220,
	peak_thr = 220,
	peak_thr_at = 0,
	survival_pct = 99,
	top_threats = {},
	axe_dunk_floor = 0,
	ice_blast_active = false,
	builtin_conflict = false,
	builtin_checked_at = 0,
	builtin_widget = nil,

	-- Draggable HUD pill
	hud_x = nil,
	hud_y = nil,
	hud_drag = false,
	hud_drag_ox = 0,
	hud_drag_oy = 0,

	-- Updater state
	upd = {
		status = "idle",
		remote_ver = nil,
		remote_sha = nil,
		remote_changelog = nil,
		card_open = false,
		changelog_open = false,
		last_check_at = 0,
		busy = false,
		err = nil,
	},
}

local H = {}
local R = {
	fonts_loaded = false,
	f_bold = nil,
	f_reg = nil,
	f_small = nil,
	armlet_img = nil,
	text_sz = {},
	text_sz_n = 0,
	upd_btns = {},
}

-- ============================================================================
-- Core Helpers & Math
-- ============================================================================
function H.now()
	return (GameRules and GameRules.GetGameTime and GameRules.GetGameTime()) or os.clock()
end

function H.ping()
	if NetChannel and type(NetChannel.GetAvgLatency) == "function" then
		local ok, p = pcall(NetChannel.GetAvgLatency, Enum.Flow.FLOW_OUTGOING)
		if ok and type(p) == "number" and p >= 0 and p < 1.5 then
			local ok2, p2 = pcall(NetChannel.GetAvgLatency, Enum.Flow.FLOW_INCOMING)
			local inc = (ok2 and type(p2) == "number" and p2 >= 0 and p2 < 1.5) and p2 or p
			return math.max(0.01, (p + inc) * 0.5)
		end
	end
	return 0.045
end

function H.clamp(v, lo, hi)
	if v < lo then return lo end
	if v > hi then return hi end
	return v
end

function H.dist2d(a, b)
	if not a or not b then return math.huge end
	local dx = a.x - b.x
	local dy = a.y - b.y
	return math.sqrt(dx * dx + dy * dy)
end

function H.same_entity(a, b)
	if not a or not b then return false end
	if a == b then return true end
	return Entity.IsEntity(a) and Entity.IsEntity(b) and Entity.GetIndex(a) == Entity.GetIndex(b)
end

function H.dbg(msg)
	if ui.debug and ui.debug:Get() then
		Log.Write("[ArmletPro] " .. tostring(msg))
	end
end

function H.armor_mult(me)
	local armor = (NPC.GetPhysicalArmorValue and NPC.GetPhysicalArmorValue(me, false)) or 0
	return 1.0 - (0.06 * armor) / (1.0 + 0.06 * math.abs(armor))
end

function H.magic_mult(me)
	local mr = (NPC.GetMagicalArmorValue and NPC.GetMagicalArmorValue(me)) or 0.25
	return H.clamp(1.0 - mr, 0.05, 2.0)
end

function H.mitigate(me, raw, kind)
	if not raw or raw <= 0 then return 0 end
	if kind == "pure" then return raw end
	if kind == "magic" then return raw * H.magic_mult(me) end
	return raw * H.armor_mult(me)
end

function H.is_facing_pos(unit, target_pos, cos_thr)
	if not unit or not target_pos or not Entity.GetRotation then return true end
	local up = Entity.GetAbsOrigin(unit)
	if not up then return true end
	local dx, dy = target_pos.x - up.x, target_pos.y - up.y
	local len = math.sqrt(dx * dx + dy * dy)
	if len < 1 then return true end
	local fwd = Entity.GetRotation(unit):GetForward()
	if not fwd then return true end
	local fl = math.sqrt(fwd.x * fwd.x + fwd.y * fwd.y)
	if fl < 0.001 then return true end
	local dot = (dx * fwd.x + dy * fwd.y) / (len * fl)
	return dot >= (cos_thr or 0.55)
end

function H.point_to_segment_dist2d(p, a, b)
	local abx, aby = b.x - a.x, b.y - a.y
	local len2 = abx * abx + aby * aby
	if len2 < 1e-4 then return H.dist2d(p, a), 0 end
	local t = H.clamp(((p.x - a.x) * abx + (p.y - a.y) * aby) / len2, 0, 1)
	local cx, cy = a.x + abx * t, a.y + aby * t
	local dx, dy = p.x - cx, p.y - cy
	return math.sqrt(dx * dx + dy * dy), t
end

function H.get_armlet(me)
	if not me then return nil end
	local it = NPC.GetItem(me, K.ITEM_NAME, true)
	if it and Item.IsItemEnabled(it) then
		return it
	end
	return nil
end

function H.is_armlet_on(me, armlet)
	if not me or not armlet then return false end
	if Ability.GetToggleState and Ability.GetToggleState(armlet) then
		return true
	end
	return NPC.HasModifier(me, K.MOD_ARMLET)
end

function H.can_toggle_now(me, armlet)
	if not me or not armlet then return false end
	if not Entity.IsAlive(me) then return false end
	if NPC.IsStunned(me) then return false end
	if NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_HEXED) then return false end
	if NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_MUTED) then return false end
	if NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE) then return false end
	if NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_OUT_OF_GAME) then return false end
	if NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_NIGHTMARED) then return false end
	if (not ui.allow_channel:Get()) and NPC.IsChannellingAbility(me) then return false end
	return true
end

function H.send_armlet_toggle(me, armlet)
	local pl = Players.GetLocal()
	if not pl or not me or not armlet then return false end
	Player.PrepareUnitOrders(
		pl,
		Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TOGGLE,
		nil,
		Vector(0, 0, 0),
		armlet,
		Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY,
		me,
		false,
		false,
		false,
		true,
		K.ORDER_ID,
		false
	)
	return true
end

function H.check_builtin_conflict(now)
	if not ui.warn_builtin:Get() then
		state.builtin_conflict = false
		return
	end
	if now - state.builtin_checked_at < 2.0 then return end
	state.builtin_checked_at = now
	if not state.builtin_widget and Menu and type(Menu.Find) == "function" then
		state.builtin_widget = Menu.Find("Miscellaneous", "In Game", "Armlet Abuse", "Main", "Armlet Abuse", "Enable")
			or Menu.Find("Miscellaneous", "In Game", "Armlet Abuse", "Main", "Main", "Enable")
	end
	if state.builtin_widget and type(state.builtin_widget.Get) == "function" then
		local ok, val = pcall(state.builtin_widget.Get, state.builtin_widget)
		state.builtin_conflict = (ok and val == true)
	else
		state.builtin_conflict = false
	end
end

-- ============================================================================
-- Threat, DoT, Projectile & Dynamic Threshold Engine
-- ============================================================================
function H.update_dots_and_hp(me, now)
	local hp = Entity.GetHealth(me) or 0
	if state.last_hp ~= nil then
		local delta = state.last_hp - hp
		-- Detect real non-drain damage ticks (Armlet drains ~45 HP/s = ~1.5 HP per 33ms tick; real DoT/hits drop >= 6 HP)
		if delta >= 6 then
			local gap = now - state.last_dot_tick_at
			if state.dot_active and gap >= 0.14 and gap <= 3.2 then
				-- Smoothly learn live DoT tick interval!
				state.dot_measured_iv = state.dot_measured_iv * 0.55 + gap * 0.45
			end
			state.last_dot_tick_at = now
			state.last_damage_at = now
			state.last_combat_at = now
		end
	end
	state.last_hp = hp
	state.last_hp_time = now

	local ice_blast = false
	local dot_cnt = 0
	local fastest_iv = 1.5
	local mods = NPC.GetModifiers(me)
	if mods then
		for i = 1, #mods do
			local m = mods[i]
			local mn = Modifier.GetName(m)
			if mn then
				if K.ANTI_TOGGLE_OFF_MODS[mn] then
					ice_blast = true
				end
				local iv = K.DOT_MODS[mn]
				if iv then
					dot_cnt = dot_cnt + 1
					if iv < fastest_iv then fastest_iv = iv end
				end
			end
		end
	end
	state.ice_blast_active = ice_blast
	state.dot_active = dot_cnt > 0
	state.dot_count = dot_cnt
	state.dot_fastest_iv = fastest_iv
	if dot_cnt > 0 then
		state.last_combat_at = now
	end
end

function H.scan_threats(me, now, force_scan)
	local hp = Entity.GetHealth(me) or 0
	-- Throttle heavy threat scan to 0.05s when healthy and not forced (keeps FPS maxed!)
	if (not force_scan) and hp > (state.dyn_thr + 220) and (now - state.last_scan_at) < 0.05 then
		return state.last_enemy_near, state.last_melee_dmg, state.last_melee_eta
	end
	state.last_scan_at = now

	local mp = Entity.GetAbsOrigin(me)
	if not mp then return false, 0, math.huge end

	local scan_r = ui.radius:Get() or 1050
	local ping = H.ping()
	local arm_m = H.armor_mult(me)
	local mag_m = H.magic_mult(me)
	local threats = {}
	local total_burst = 0
	local max_single = 0
	local axe_floor = 0
	local melee_incoming_dmg = 0
	local melee_min_eta = math.huge
	local enemy_near = false

	-- 1. Scan Heroes, Illusions, Creeps, Summons & Roshan
	local units = Entity.GetUnitsInRadius and Entity.GetUnitsInRadius(me, scan_r, Enum.TeamType.TEAM_ENEMY) or nil
	if not units then
		units = Heroes.InRadius(mp, scan_r, Entity.GetTeamNum(me), Enum.TeamType.TEAM_ENEMY)
	end
	if units then
		for i = 1, #units do
			local u = units[i]
			if u and Entity.IsAlive(u) and not Entity.IsDormant(u) and not Entity.IsSameTeam(me, u) then
				local up = Entity.GetAbsOrigin(u)
				if up then
					local d = H.dist2d(mp, up)
					if d <= scan_r then
						local is_hero = NPC.IsHero(u)
						local is_illu = NPC.IsIllusion(u)
						local is_tower = NPC.IsTower(u)
						local is_rosh = NPC.IsRoshan and NPC.IsRoshan(u)
						local atk_r = (NPC.GetAttackRange(u) or 150) + (NPC.GetAttackRangeBonus(u) or 0) + 90

						if is_hero or is_tower or is_rosh then
							enemy_near = true
						end

						-- Axe Culling Blade check!
						if ui.anti_axe:Get() and is_hero and not is_illu and NPC.GetUnitName(u) == "npc_dota_hero_axe" and d <= 650 then
							local cb = NPC.GetAbility(u, "axe_culling_blade")
							if cb and Ability.GetLevel(cb) > 0 and Ability.GetCooldown(cb) <= 1.0 then
								local lvl = H.clamp(Ability.GetLevel(cb), 1, 3)
								local dunk = Ability.GetLevelSpecialValueFor(cb, "damage") or K.AXE_DUNK_THR[lvl] or 350
								if dunk <= 0 then dunk = K.AXE_DUNK_THR[lvl] or 350 end
								axe_floor = math.max(axe_floor, dunk + 65)
							end
						end

						-- Physical hit damage (mitigated)
						local raw_atk = (NPC.GetTrueMaximumDamage and NPC.GetTrueMaximumDamage(u)) or 65
						if is_illu then raw_atk = raw_atk * 0.38 end
						local phys_hit = raw_atk * arm_m

						local can_hit_soon = (d <= atk_r + 120)
						local attacking_me = NPC.IsAttacking(u) and d <= (atk_r + 60) and H.is_facing_pos(u, mp, 0.55)
						if attacking_me then
							state.last_combat_at = now
							-- Melee instant swing detection
							if not NPC.IsRanged(u) and ui.melee_sync:Get() then
								melee_incoming_dmg = melee_incoming_dmg + phys_hit
								if 0.12 < melee_min_eta then melee_min_eta = 0.12 end
							end
						end

						-- Hero spell burst potential if within range
						local spell_burst = 0
						if is_hero and not is_illu then
							for s = 0, 5 do
								local ab = NPC.GetAbilityByIndex(u, s)
								if ab and Ability.GetLevel(ab) > 0 and Ability.GetCooldown(ab) <= 0.4 then
									local an = Ability.GetName(ab)
									local info = an and K.DANGEROUS_CASTS[an]
									if info and d <= (info.range + 150) then
										local raw_s = (info.dmg_key and Ability.GetLevelSpecialValueFor(ab, info.dmg_key)) or info.base
										if not raw_s or raw_s <= 0 then raw_s = info.base end
										local mit_s = (info.kind == "pure") and raw_s or (info.kind == "magic" and (raw_s * mag_m) or (raw_s * arm_m))
										if mit_s > spell_burst then spell_burst = mit_s end

										-- Live cast-phase detection!
										if ui.melee_sync:Get() and Ability.IsInAbilityPhase(ab) and H.is_facing_pos(u, mp, 0.55) then
											local cp = Ability.GetCastPoint(ab) or 0.30
											local ckey = Entity.GetIndex(u) .. "_" .. an
											if not state.cast_threats[ckey] then
												state.cast_threats[ckey] = {
													unit = u,
													name = an,
													dmg = mit_s,
													hit_at = now + cp,
													expire_at = now + cp + 0.25,
												}
											end
										end
									end
								end
							end
						end

						local unit_threat = 0
						if is_hero and not is_illu then
							if can_hit_soon then
								unit_threat = phys_hit + (spell_burst * 0.55)
							elseif spell_burst > 0 then
								unit_threat = spell_burst * 0.65
							end
						elseif is_tower or is_rosh then
							if can_hit_soon then unit_threat = phys_hit * 1.15 end
						elseif is_illu then
							if can_hit_soon then unit_threat = phys_hit end
						else
							-- Lane/neutral creeps only count if actually close/attacking
							if attacking_me or d <= 260 then
								unit_threat = phys_hit * 0.75
							end
						end

						if unit_threat >= 20 then
							total_burst = total_burst + (attacking_me and unit_threat or (unit_threat * 0.65))
							if unit_threat > max_single then max_single = unit_threat end
							if is_hero or is_tower or is_rosh then
								local label = is_tower and "Tower" or (is_rosh and "Roshan" or (NPC.GetUnitName(u) or "Hero"):gsub("^npc_dota_hero_", ""))
								threats[#threats + 1] = { name = label, dmg = math.floor(unit_threat + 0.5), active = attacking_me }
							end
						end
					end
				end
			end
		end
	end

	-- 2. Also scan enemy Towers specifically (in case Entity.GetUnitsInRadius omits buildings)
	if NPCs and type(NPCs.InRadius) == "function" then
		local npcs = NPCs.InRadius(mp, 900, Entity.GetTeamNum(me), Enum.TeamType.TEAM_ENEMY)
		if npcs then
			for i = 1, #npcs do
				local n = npcs[i]
				if n and Entity.IsAlive(n) and NPC.IsTower(n) then
					local d = H.dist2d(mp, Entity.GetAbsOrigin(n))
					if d <= 860 then
						enemy_near = true
						local t_dmg = ((NPC.GetTrueMaximumDamage and NPC.GetTrueMaximumDamage(n)) or 110) * arm_m
						if t_dmg > max_single then max_single = t_dmg end
					end
				end
			end
		end
	end

	-- 3. Sort top threats for HUD
	table.sort(threats, function(a, b) return a.dmg > b.dmg end)
	state.top_threats = {}
	for i = 1, math.min(4, #threats) do
		state.top_threats[i] = threats[i]
	end
	state.axe_dunk_floor = axe_floor

	-- 4. Compute Dynamic Auto-Threshold with smooth decay
	local min_t = ui.min_thr:Get() or 220
	if ui.huskar_mode:Get() and NPC.GetUnitName(me) == "npc_dota_hero_huskar" then
		min_t = math.max(120, min_t - 60)
	end
	local max_t = math.max(min_t, ui.max_thr:Get() or 500)
	local margin = ui.margin:Get() or 75

	local raw_thr
	if ui.auto_thr:Get() then
		local dot_pad = state.dot_active and (35 + state.dot_count * 25) or 0
		local ping_pad = math.floor(ping * 350)
		local calc = math.max(max_single, total_burst * 0.72) + margin + dot_pad + ping_pad
		raw_thr = H.clamp(math.floor(calc + 0.5), min_t, max_t)
	else
		raw_thr = min_t
	end
	if axe_floor > 0 then
		raw_thr = math.max(raw_thr, math.min(max_t + 120, axe_floor))
	end

	local hold_sec = (ui.hold_ms:Get() or 1400) / 1000.0
	if raw_thr >= state.peak_thr then
		state.peak_thr = raw_thr
		state.peak_thr_at = now
		state.dyn_thr = raw_thr
	else
		if (now - state.peak_thr_at) >= hold_sec then
			state.peak_thr = raw_thr
			state.dyn_thr = raw_thr
		else
			state.dyn_thr = state.peak_thr
		end
	end

	-- 5. Compute Survival Chance % (accounts for ping, DoT speed, burst vs 550 HP gain, Ice Blast)
	if state.ice_blast_active then
		state.survival_pct = 5
	else
		local risk = 0
		if state.dot_active then
			risk = risk + (state.dot_fastest_iv <= 0.25 and 42 or (state.dot_fastest_iv <= 0.55 and 22 or 10))
			risk = risk + math.max(0, state.dot_count - 1) * 8
		end
		risk = risk + math.max(0, (ping - 0.04) * 180)
		if total_burst > 480 then
			risk = risk + math.min(35, (total_burst - 480) * 0.08)
		end
		if not ui.pipeline:Get() then
			risk = risk + math.floor(ping * 120)
		end
		state.survival_pct = H.clamp(math.floor(99 - risk), 10, 99)
	end

	state.last_enemy_near = enemy_near
	state.last_melee_dmg = melee_incoming_dmg
	state.last_melee_eta = melee_min_eta
	return enemy_near, melee_incoming_dmg, melee_min_eta
end

function H.update_projectiles_and_casts(me, now)
	local mp = Entity.GetAbsOrigin(me)
	local soonest_eta = math.huge
	local soonest_dmg = 0
	local total_soon_dmg = 0
	local any_proj = false

	-- Advance targeted projectiles
	for key, pr in pairs(state.projs) do
		if now > (pr.created_at + 6.0) or (now - pr.impact_at) > 0.12 then
			state.projs[key] = nil
		else
			any_proj = true
			state.last_combat_at = now
			if pr.cur_pos and pr.speed > 0 and mp then
				local dt = math.max(0, now - (pr.last_t or pr.created_at))
				pr.last_t = now
				local rem_d = H.dist2d(pr.cur_pos, mp)
				local step = pr.speed * dt
				if step >= rem_d then
					pr.cur_pos = mp
					pr.impact_at = now
				else
					local dx, dy = mp.x - pr.cur_pos.x, mp.y - pr.cur_pos.y
					local f = step / math.max(1, rem_d)
					pr.cur_pos = Vector(pr.cur_pos.x + dx * f, pr.cur_pos.y + dy * f, mp.z)
					pr.impact_at = now + ((rem_d - step) / pr.speed)
				end
			end
			local eta = pr.impact_at - now
			if eta >= -0.04 and eta <= 0.65 then
				if eta < soonest_eta then
					soonest_eta = eta
					soonest_dmg = pr.dmg
				end
				if eta <= 0.30 then
					total_soon_dmg = total_soon_dmg + pr.dmg
				end
			end
		end
	end

	-- Advance cast threats
	for key, ct in pairs(state.cast_threats) do
		if now > ct.expire_at or not ct.unit or not Entity.IsAlive(ct.unit) then
			state.cast_threats[key] = nil
		else
			local eta = ct.hit_at - now
			if eta >= -0.04 and eta <= 0.55 then
				any_proj = true
				if eta < soonest_eta then
					soonest_eta = eta
					soonest_dmg = ct.dmg
				end
				if eta <= 0.30 then
					total_soon_dmg = total_soon_dmg + ct.dmg
				end
			end
		end
	end

	-- Delayed burst debuffs on hero (Laguna / Finger / Reaper's Scythe)
	local mods = NPC.GetModifiers(me)
	if mods then
		for i = 1, #mods do
			local m = mods[i]
			local mn = Modifier.GetName(m)
			local info = mn and K.DELAYED_NUKE_MODS[mn]
			if info then
				local rem = (Modifier.GetDieTime(m) or 0) - now
				if rem > 0 and rem <= 0.65 then
					local mit = H.mitigate(me, info.dmg, info.kind)
					any_proj = true
					if rem < soonest_eta then
						soonest_eta = rem
						soonest_dmg = mit
					end
					if rem <= 0.35 then
						total_soon_dmg = total_soon_dmg + mit
					end
				end
			end
		end
	end

	-- Linear skillshots aimed at us
	if mp then
		local hull = (NPC.GetHullRadius(me) or 24) + 32
		for key, lp in pairs(state.linear_projs) do
			if now > (lp.created_at + lp.max_life + 0.25) then
				state.linear_projs[key] = nil
			else
				local elapsed = math.max(0, now - lp.created_at)
				local cur_pos = lp.origin + lp.dir:Scaled(elapsed * lp.speed)
				local rem_d = lp.dist - H.dist2d(lp.origin, cur_pos)
				if rem_d > 0 then
					local end_pos = cur_pos + lp.dir:Scaled(rem_d)
					local perp_d, seg_t = H.point_to_segment_dist2d(mp, cur_pos, end_pos)
					if perp_d <= (lp.radius + hull) then
						local eta = (seg_t * rem_d) / math.max(1, lp.speed)
						if eta >= -0.03 and eta <= 0.50 then
							any_proj = true
							local mit = H.mitigate(me, 260, "magic")
							if eta < soonest_eta then
								soonest_eta = eta
								soonest_dmg = mit
							end
							if eta <= 0.30 then
								total_soon_dmg = total_soon_dmg + mit
							end
						end
					end
				end
			end
		end
	end

	return any_proj, soonest_eta, soonest_dmg, total_soon_dmg
end

-- ============================================================================
-- Core Frame-0 Pipelined Armlet Toggle Execution
-- ============================================================================
function H.start_abuse_toggle(me, armlet, is_on, now, reason)
	if not H.can_toggle_now(me, armlet) then return false end

	if not is_on then
		-- Armlet is OFF -> single instant toggle ON (+550 HP!)
		if H.send_armlet_toggle(me, armlet) then
			state.toggle_fsm = "watchdog_on"
			state.toggle_on_at = now
			state.ramp_until = now + K.RAMP_TIME + 0.02
			state.watchdog_until = now + H.ping() + 0.14
			state.last_order_at = now
			state.last_toggle_flash_at = now
			state.last_toggle_reason = reason or "ON"
			H.dbg("Armlet ON [" .. tostring(reason) .. "] HP=" .. tostring(Entity.GetHealth(me)))
			return true
		end
		return false
	end

	-- Armlet is ON -> NEVER turn OFF under AA Ice Blast!
	if ui.anti_aa:Get() and state.ice_blast_active then
		H.dbg("Blocked OFF toggle: AA Ice Blast active!")
		return false
	end

	-- NEVER turn OFF while 0.60s toggle cooldown is still active (would trap you at 1 HP!)
	local cd = Ability.GetCooldown(armlet) or 0
	if cd > 0.01 or now < state.ramp_until then
		return false
	end

	-- Send OFF now, schedule 1-tick pipelined ON!
	if H.send_armlet_toggle(me, armlet) then
		state.toggle_fsm = "need_re_on"
		state.toggle_off_at = now
		state.re_on_due_at = ui.pipeline:Get() and (now + K.TICK_SEC) or (now + H.ping() + 0.03)
		state.last_order_at = now
		state.last_toggle_flash_at = now
		state.last_toggle_reason = reason or "ABUSE"
		H.dbg("Armlet OFF->ON start [" .. tostring(reason) .. "] HP=" .. tostring(Entity.GetHealth(me)) .. " thr=" .. tostring(state.dyn_thr))
		return true
	end
	return false
end

function H.tick_toggle_fsm(me, armlet, is_on, now)
	if state.toggle_fsm == "need_re_on" then
		-- Re-enable Armlet as soon as 1 server tick passed (pipeline) OR server already confirmed OFF!
		if (not is_on) or (ui.pipeline:Get() and now >= state.re_on_due_at) then
			if H.can_toggle_now(me, armlet) then
				if H.send_armlet_toggle(me, armlet) then
					state.toggle_fsm = "watchdog_on"
					state.toggle_on_at = now
					state.ramp_until = now + K.RAMP_TIME + 0.02
					state.watchdog_until = now + H.ping() + 0.14
					state.last_order_at = now
					H.dbg("Armlet RE-ON sent (+33ms pipeline)")
				end
			end
			return true
		end
		-- Timeout safety (never get stuck in need_re_on)
		if (now - state.toggle_off_at) > 0.30 then
			state.toggle_fsm = "watchdog_on"
			state.watchdog_until = now + 0.20
		end
		return true
	elseif state.toggle_fsm == "watchdog_on" then
		-- Wait for server to reflect ON, and if a micro-stun swallowed the ON order, immediately re-send ON!
		if is_on and (now - state.toggle_on_at) >= (H.ping() + 0.04) then
			state.toggle_fsm = nil
			return false
		end
		if now >= state.watchdog_until then
			if (not is_on) and H.can_toggle_now(me, armlet) and (Ability.GetCooldown(armlet) or 0) <= 0.01 then
				H.send_armlet_toggle(me, armlet)
				state.toggle_on_at = now
				state.ramp_until = now + K.RAMP_TIME + 0.02
				state.watchdog_until = now + H.ping() + 0.16
				H.dbg("Armlet Watchdog: recovered stuck-OFF -> ON!")
				return true
			end
			state.toggle_fsm = nil
		end
		return false
	end
	return false
end

-- Check if this exact moment is safe to execute OFF->ON without dying in the 33ms gap
function H.is_safe_toggle_window(me, hp, is_on, now, proj_eta, proj_dmg, melee_dmg, melee_eta)
	-- Turning ON from OFF is ALWAYS safe!
	if not is_on then return true end

	local ping = H.ping()
	local gap = ui.pipeline:Get() and (K.TICK_SEC + 0.025) or (ping * 1.6 + 0.04)

	-- 1. Projectile timing check: NEVER toggle OFF right before a survivable hit lands!
	if ui.proj_sync:Get() and proj_eta < (gap + 0.06) and proj_eta >= -0.02 and proj_dmg > 15 then
		-- If we survive this hit, wait 1-2 ticks for it to land, THEN toggle right after!
		if (hp - proj_dmg) > 25 then
			return false
		end
		-- If incoming lethal hit is already closer than our pipeline gap, toggling at 1 HP won't save us either
		if proj_eta < gap then
			return false
		end
	end

	-- 2. Melee swing timing check: if a survivable melee hit lands within gap + 0.06s, wait for it then toggle!
	if ui.melee_sync:Get() and melee_dmg > 20 and melee_eta < (gap + 0.06) and melee_eta >= -0.02 then
		if (hp - melee_dmg) > 30 then
			return false
		end
	end

	-- 3. DoT tick-sync check: if a DoT is ticking on us, prefer toggling right AFTER a tick (0.00-0.14s after last tick),
	-- UNLESS HP is critically low (<= 105 HP) where waiting for next tick could kill us!
	if ui.dot_sync:Get() and state.dot_active and hp > 105 then
		local iv = math.min(state.dot_fastest_iv, state.dot_measured_iv)
		if iv >= 0.35 then
			local since_tick = now - state.last_dot_tick_at
			local until_next = iv - since_tick
			-- If next DoT tick is imminent (within gap + 0.06s), wait for the tick to hit first!
			if since_tick > 0.14 and until_next > -0.02 and until_next <= (gap + 0.06) then
				return false
			end
		end
	end

	return true
end

-- ============================================================================
-- Main Armlet Decision Loop
-- ============================================================================
function H.run_armlet_logic(me, armlet, now)
	local is_on = H.is_armlet_on(me, armlet)
	local hp = Entity.GetHealth(me) or 0
	local max_hp = Entity.GetMaxHealth(me) or 1
	local cd = Ability.GetCooldown(armlet) or 0
	local ping = H.ping()

	-- 0. Finish any active pipelined OFF->ON / watchdog transition first!
	if H.tick_toggle_fsm(me, armlet, is_on, now) then
		return
	end

	-- 1. Track live DoTs, HP drops, projectiles, casts & threats
	H.update_dots_and_hp(me, now)
	local any_proj, proj_eta, proj_dmg, total_soon_dmg = H.update_projectiles_and_casts(me, now)
	local enemy_near, melee_dmg, melee_eta = H.scan_threats(me, now, any_proj or hp <= (state.dyn_thr + 220))
	local thr = state.dyn_thr

	-- 2. Manual Safe Toggle Hotkey (one-tap synced toggle!)
	local mk_down = (not Input.IsInputCaptured()) and ui.manual_key:IsDown()
	if mk_down and not state.manual_key_was_down then
		state.manual_pending_until = now + 0.85
	end
	state.manual_key_was_down = mk_down
	if state.manual_pending_until > now then
		if H.is_safe_toggle_window(me, hp, is_on, now, proj_eta, proj_dmg, melee_dmg, melee_eta) then
			if H.start_abuse_toggle(me, armlet, is_on, now, "MANUAL") then
				state.manual_pending_until = 0
				return
			end
		end
	end

	-- 3. Emergency / Lethal Incoming Projectile or Cast (BEFORE impact if lethal, or toggle ON if OFF!)
	local lead = (ui.pipeline:Get() and 0.16 or (0.14 + ping)) + ping
	if ui.proj_sync:Get() and any_proj and total_soon_dmg > 0 then
		local post_hp = hp - total_soon_dmg
		-- Case A: Armlet is OFF and hit drops us below threshold -> INSTANT ON!
		if (not is_on) and proj_eta <= (lead + 0.25) and post_hp <= thr then
			if H.start_abuse_toggle(me, armlet, false, now, "PROJ_ON") then return end
		end
		-- Case B: Armlet is ON and incoming hit would KILL us (or drop below Axe dunk!) -> toggle early enough to gain HP!
		local fatal_floor = math.max(35, state.axe_dunk_floor)
		if is_on and cd <= 0.01 and now >= state.ramp_until and post_hp <= fatal_floor then
			if proj_eta >= (K.TICK_SEC + 0.04) and proj_eta <= (lead + 0.35) then
				if H.start_abuse_toggle(me, armlet, true, now, "LETHAL_PROJ") then return end
			end
		end
	end

	-- 4. Core HP Threshold Abuse!
	local in_danger = enemy_near or any_proj or state.dot_active or ((now - state.last_damage_at) <= 2.5)
	if hp <= thr and (in_danger or (is_on and hp <= math.min(thr, 180))) then
		if not is_on then
			if in_danger and H.start_abuse_toggle(me, armlet, false, now, "LOW_HP_ON") then
				return
			end
		elseif cd <= 0.01 and now >= state.ramp_until then
			if H.is_safe_toggle_window(me, hp, true, now, proj_eta, proj_dmg, melee_dmg, melee_eta) then
				if H.start_abuse_toggle(me, armlet, true, now, "THR_" .. tostring(thr)) then
					return
				end
			end
		end
	end

	-- 5. Smart Auto-ON when attacking Heroes / Roshan / Towers
	if (not is_on) and (ui.auto_on_atk:Get() or ui.auto_on_obj:Get()) and NPC.IsAttacking(me) and (now - state.last_order_at) >= 0.15 then
		local mp = Entity.GetAbsOrigin(me)
		local atk_r = (NPC.GetAttackRange(me) or 150) + (NPC.GetAttackRangeBonus(me) or 0) + 140
		local want_on = false
		if ui.auto_on_atk:Get() then
			local near_h = Heroes.InRadius(mp, atk_r, Entity.GetTeamNum(me), Enum.TeamType.TEAM_ENEMY)
			if near_h then
				for i = 1, #near_h do
					local h = near_h[i]
					if h and Entity.IsAlive(h) and not Entity.IsDormant(h) and H.is_facing_pos(me, Entity.GetAbsOrigin(h), 0.72) then
						want_on = true
						break
					end
				end
			end
		end
		if (not want_on) and ui.auto_on_obj:Get() and NPCs and type(NPCs.InRadius) == "function" then
			local near_n = NPCs.InRadius(mp, atk_r, Entity.GetTeamNum(me), Enum.TeamType.TEAM_ENEMY)
			if near_n then
				for i = 1, #near_n do
					local n = near_n[i]
					if n and Entity.IsAlive(n) and (NPC.IsTower(n) or NPC.IsBarracks(n) or (NPC.IsRoshan and NPC.IsRoshan(n)) or Entity.GetClassName(n) == "C_DOTA_BaseNPC_Fort")
						and H.is_facing_pos(me, Entity.GetAbsOrigin(n), 0.72) then
						want_on = true
						break
					end
				end
			end
		end
		if want_on and H.can_toggle_now(me, armlet) then
			if H.send_armlet_toggle(me, armlet) then
				state.last_order_at = now
				state.last_combat_at = now
				state.ramp_until = now + K.RAMP_TIME
				H.dbg("Auto-ON: Attacking target")
				return
			end
		end
	end

	-- 6. Smart Auto-OFF when completely safe out of combat (never kills you, never turns off under AA Ice Blast / DoTs / projectiles!)
	if is_on and ui.auto_off_safe:Get() and (not enemy_near) and (not any_proj) and (not state.dot_active) and (not state.ice_blast_active) then
		local delay = ui.auto_off_delay:Get() or 3
		local max_pct = ui.auto_off_hp:Get() or 85
		local cur_pct = (hp / math.max(1, max_hp)) * 100
		if (not NPC.IsAttacking(me)) and (now - state.last_combat_at) >= delay and (now - state.last_damage_at) >= delay
			and cur_pct <= max_pct and hp > (thr + 40) and cd <= 0.01 and now >= state.ramp_until and (now - state.last_order_at) >= 0.40 then
			if H.can_toggle_now(me, armlet) then
				if H.send_armlet_toggle(me, armlet) then
					state.last_order_at = now
					H.dbg("Auto-OFF: Safe out of combat")
					return
				end
			end
		end
	end
end

-- ============================================================================
-- Live GitHub Auto-Updater (ro33-it/armlet-pro)
-- ============================================================================
function H.parse_ver(s)
	if type(s) ~= "string" then return nil end
	local a, b, c = s:match("v?(%d+)%.(%d+)%.(%d+)")
	if not a then return nil end
	return { tonumber(a), tonumber(b), tonumber(c) }
end

function H.ver_gt(a, b)
	local va, vb = H.parse_ver(a), H.parse_ver(b)
	if not va or not vb then return false end
	for i = 1, 3 do
		if va[i] ~= vb[i] then return va[i] > vb[i] end
	end
	return false
end

function H.upd_url(mirror, ref, file)
	local base = mirror.base .. ref .. "/" .. file
	if mirror.bust then
		return base .. "?t=" .. tostring(math.floor(os.time()))
	end
	return base
end

function H.upd_http_get(url, cb)
	if not HTTP or type(HTTP.Request) ~= "function" then
		cb(false, "no HTTP API")
		return
	end
	local ok = pcall(HTTP.Request, "GET", url, { headers = { ["User-Agent"] = "ArmletPro-Updater" } }, function(resp)
		if resp and resp.code == 200 and type(resp.response) == "string" and #resp.response > 0 then
			cb(true, resp.response)
		else
			cb(false, resp and tostring(resp.code) or "err")
		end
	end)
	if not ok then cb(false, "pcall err") end
end

function H.upd_fetch_first(file, ref, cb)
	local idx = 1
	local function step()
		local m = K.UPD_MIRRORS[idx]
		if not m then
			cb(false, "all mirrors failed")
			return
		end
		idx = idx + 1
		H.upd_http_get(H.upd_url(m, ref, file), function(ok, body)
			if ok then cb(true, body) else step() end
		end)
	end
	step()
end

function H.upd_parse_changelog(body, target_ver)
	if type(body) ~= "string" then return nil end
	local lang = loc.GetLanguage()
	local blocks = {}
	local cur_ver, cur_lang
	for line in body:gmatch("[^\r\n]+") do
		local v = line:match("^%[(v?%d+%.%d+%.%d+)%]")
		if v then
			cur_ver = v
			cur_lang = nil
			blocks[cur_ver] = { ru = {}, en = {} }
		elseif cur_ver then
			local lg = line:match("^(%a%a):%s*$")
			if lg == "ru" or lg == "en" then
				cur_lang = lg
			elseif cur_lang and line:match("^%-%s+(.+)") then
				local item = line:match("^%-%s+(.+)")
				blocks[cur_ver][cur_lang][#blocks[cur_ver][cur_lang] + 1] = item
			end
		end
	end
	local b = target_ver and blocks[target_ver] or nil
	if b then
		local list = (#b[lang] > 0) and b[lang] or b.en
		if #list > 0 then return list end
	end
	return nil
end

function H.upd_check(manual)
	if state.upd.busy then return end
	state.upd.busy = true
	state.upd.status = "checking"
	state.upd.last_check_at = H.now()

	local function check_ref(ref)
		H.upd_fetch_first("version.txt", ref, function(ok, body)
			if not ok then
				state.upd.busy = false
				state.upd.status = "error"
				state.upd.err = body
				return
			end
			local rv = body:match("(v?%d+%.%d+%.%d+)")
			state.upd.remote_ver = rv
			state.upd.remote_sha = ref
			if rv and H.ver_gt(rv, K.VERSION) then
				state.upd.status = "available"
				H.upd_fetch_first("changelog.txt", ref, function(ok_c, cbody)
					if ok_c then
						state.upd.remote_changelog = H.upd_parse_changelog(cbody, rv)
					end
					state.upd.busy = false
					local mode = ui.upd_mode:Get()
					if mode == 1 and not Engine.IsInGame() then
						H.upd_install()
					elseif manual or mode == 0 then
						state.upd.card_open = true
					end
				end)
			else
				state.upd.busy = false
				state.upd.status = "latest"
				if manual then
					H.dbg("Up to date (" .. K.VERSION .. ")")
				end
			end
		end)
	end

	H.upd_http_get(K.UPD_HEAD_API, function(ok, body)
		local sha = ok and body:match('"sha"%s*:%s*"([%x]+)"') or nil
		check_ref(sha or "main")
	end)
end

function H.upd_install()
	if state.upd.busy then return end
	state.upd.busy = true
	state.upd.status = "installing"
	local ref = state.upd.remote_sha or "main"
	H.upd_fetch_first(K.UPD_FILE, ref, function(ok, body)
		state.upd.busy = false
		if (not ok) or (not body) or (#body < K.UPD_MIN_BYTES) or (not body:find("return script", 1, true)) then
			state.upd.status = "error"
			state.upd.err = "invalid payload"
			return
		end
		local path = "scripts/" .. K.UPD_FILE
		local f = io.open(path, "wb")
		if f then
			f:write(body)
			f:close()
			state.upd.status = "installed"
			state.upd.card_open = true
			H.dbg("Updated to " .. tostring(state.upd.remote_ver) .. "!")
		else
			state.upd.status = "error"
			state.upd.err = "io write failed"
		end
	end)
end

ui.upd_check:SetCallback(function() H.upd_check(true) end)
ui.upd_changelog:SetCallback(function() state.upd.changelog_open = not state.upd.changelog_open end)

-- ============================================================================
-- Draggable HUD Pill & World Indicator (Ultra-Light, Cached Font Metrics)
-- ============================================================================
function R.ensure_fonts()
	if R.fonts_loaded then return end
	R.f_bold = Render.LoadFont("MuseoSansEx", Enum.FontCreate.FONTFLAG_ANTIALIAS, 700)
	R.f_reg = Render.LoadFont("MuseoSansEx", Enum.FontCreate.FONTFLAG_ANTIALIAS, 500)
	R.f_small = Render.LoadFont("MuseoSansEx", Enum.FontCreate.FONTFLAG_ANTIALIAS, 500)
	R.armlet_img = Render.LoadImage and Render.LoadImage(K.ICON_ARMLET) or nil
	R.fonts_loaded = true
end

function R.text_size(font, sz, txt)
	local k = tostring(sz) .. ":" .. txt
	local v = R.text_sz[k]
	if v then return v end
	local s = Render.TextSize(font, sz, txt)
	if #txt < 64 then
		if R.text_sz_n > 256 then
			R.text_sz = {}
			R.text_sz_n = 0
		end
		R.text_sz[k] = s
		R.text_sz_n = R.text_sz_n + 1
	end
	return s
end

function R.load_hud_pos(scr)
	if state.hud_x and state.hud_y then return end
	local saved_x = db and db[K.DB_KEY .. "_hx"]
	local saved_y = db and db[K.DB_KEY .. "_hy"]
	if type(saved_x) == "number" and type(saved_y) == "number" then
		state.hud_x = H.clamp(saved_x, 8, math.max(8, scr.x - 160))
		state.hud_y = H.clamp(saved_y, 8, math.max(8, scr.y - 80))
	else
		state.hud_x = math.floor(scr.x * 0.5 - 115)
		state.hud_y = math.floor(scr.y * 0.78)
	end
end

function R.save_hud_pos()
	if db and state.hud_x and state.hud_y then
		db[K.DB_KEY .. "_hx"] = state.hud_x
		db[K.DB_KEY .. "_hy"] = state.hud_y
	end
end

function R.draw_hud_pill(me, armlet, scr, now)
	if not ui.hud_enable:Get() then return end
	R.load_hud_pos(scr)

	local sc = (ui.hud_scale:Get() or 100) / 100.0
	local compact = ui.hud_compact:Get()
	local is_on = H.is_armlet_on(me, armlet)
	local ramp_rem = math.max(0, state.ramp_until - now)

	local show_threats = (not compact) and ui.hud_threats:Get() and (#state.top_threats > 0)
	local show_warn = state.builtin_conflict == true
	local w = math.floor((compact and 168 or 230) * sc)
	local base_h = math.floor((compact and 38 or 54) * sc)
	local extra_h = (show_threats and math.floor((14 + #state.top_threats * 14) * sc) or 0)
		+ (show_warn and math.floor(18 * sc) or 0)
	local h = base_h + extra_h
	local x, y = state.hud_x, state.hud_y

	-- Mouse drag handling
	local mx, my = Input.GetCursorPos()
	local lmb = Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1)
	if lmb and not Menu.Opened() then
		if state.hud_drag then
			state.hud_x = H.clamp(mx - state.hud_drag_ox, 4, math.max(4, scr.x - w - 4))
			state.hud_y = H.clamp(my - state.hud_drag_oy, 4, math.max(4, scr.y - h - 4))
			x, y = state.hud_x, state.hud_y
		elseif mx >= x and mx <= (x + w) and my >= y and my <= (y + h) then
			state.hud_drag = true
			state.hud_drag_ox = mx - x
			state.hud_drag_oy = my - y
		end
	elseif state.hud_drag then
		state.hud_drag = false
		R.save_hud_pos()
	end

	-- Colors
	local accent
	local status_txt
	if state.ice_blast_active then
		accent = Color(95, 195, 255, 255)
		status_txt = L("arp_ui_state_aa")
	elseif ramp_rem > 0.02 then
		accent = Color(255, 185, 65, 255)
		status_txt = string.format("%s %.2fs", L("arp_ui_state_ramp"), ramp_rem)
	elseif is_on then
		accent = Color(255, 88, 88, 255)
		status_txt = L("arp_ui_state_on")
	else
		accent = Color(145, 155, 175, 255)
		status_txt = L("arp_ui_state_off")
	end

	local surv = state.survival_pct
	local surv_col = (surv >= 80) and Color(90, 235, 130, 255)
		or ((surv >= 55) and Color(255, 200, 75, 255) or Color(255, 85, 85, 255))

	local r = math.floor(10 * sc)
	local bg = Color(14, 16, 22, 224)
	local border = (now - state.last_toggle_flash_at <= 0.45) and Color(255, 120, 90, 235) or Color(accent.r, accent.g, accent.b, 145)

	Render.FilledRect(Vec2(x, y), Vec2(x + w, y + h), bg, r)
	Render.Rect(Vec2(x, y), Vec2(x + w, y + h), border, r, Enum.DrawFlags.None, 1.4)

	-- Accent bar on left
	Render.FilledRect(Vec2(x + 2, y + 6), Vec2(x + 5, y + h - 6), accent, 2)

	local pad = math.floor(12 * sc)
	local fs_big = math.max(10, math.floor(14 * sc))
	local fs_sm = math.max(9, math.floor(11 * sc))

	if compact then
		local t1 = string.format("%d HP", state.dyn_thr)
		local t2 = string.format("%d%%", surv)
		Render.Text(R.f_bold, fs_big, t1, Vec2(x + pad, y + math.floor(10 * sc)), Color(245, 248, 255, 255))
		local s2 = R.text_size(R.f_bold, fs_big, t2)
		Render.Text(R.f_bold, fs_big, t2, Vec2(x + w - pad - s2.x, y + math.floor(10 * sc)), surv_col)
	else
		local top_y = y + math.floor(7 * sc)
		local title = "ARMLET  " .. status_txt
		Render.Text(R.f_bold, fs_sm, title, Vec2(x + pad, top_y), accent)

		-- Badges (DoT)
		local bx = x + w - pad
		if state.dot_active then
			local dt_t = L("arp_ui_dot")
			local s = R.text_size(R.f_bold, fs_sm - 1, dt_t)
			bx = bx - s.x - 4
			Render.Text(R.f_bold, fs_sm - 1, dt_t, Vec2(bx, top_y), Color(185, 125, 255, 255))
		end

		local row2_y = y + math.floor(25 * sc)
		local thr_txt = string.format("%s: %d HP", L("arp_ui_thr"), state.dyn_thr)
		local surv_txt = string.format("%s %d%%", L("arp_ui_surv"), surv)
		Render.Text(R.f_bold, fs_big, thr_txt, Vec2(x + pad, row2_y), Color(245, 248, 255, 255))
		local ss = R.text_size(R.f_bold, fs_big, surv_txt)
		Render.Text(R.f_bold, fs_big, surv_txt, Vec2(x + w - pad - ss.x, row2_y), surv_col)

		local cur_y = y + base_h
		if show_threats then
			Render.FilledRect(Vec2(x + pad, cur_y - 2), Vec2(x + w - pad, cur_y - 1), Color(255, 255, 255, 28), 0)
			cur_y = cur_y + math.floor(4 * sc)
			for i = 1, #state.top_threats do
				local th = state.top_threats[i]
				local nm = th.name:sub(1, 14)
				local dm = string.format("-%d", th.dmg)
				local col = th.active and Color(255, 110, 100, 255) or Color(200, 208, 224, 225)
				Render.Text(R.f_reg, fs_sm, nm, Vec2(x + pad, cur_y), col)
				local ds = R.text_size(R.f_bold, fs_sm, dm)
				Render.Text(R.f_bold, fs_sm, dm, Vec2(x + w - pad - ds.x, cur_y), col)
				cur_y = cur_y + math.floor(14 * sc)
			end
		end
		if show_warn then
			Render.Text(R.f_bold, fs_sm - 1, L("arp_ui_builtin_warn"), Vec2(x + pad, cur_y + 2), Color(255, 210, 70, 255))
		end
	end
end

function R.draw_world_tag(me, now)
	if not ui.hud_world:Get() then return end
	local show_flash = (now - state.last_toggle_flash_at) <= 0.85
	if not show_flash and not state.ice_blast_active then return end
	local mp = Entity.GetAbsOrigin(me)
	if not mp then return end
	local sp, vis = Render.WorldToScreen(Vector(mp.x, mp.y, mp.z - 25))
	if not vis or not sp then return end

	local txt = state.ice_blast_active and "ICE BLAST — NO OFF!" or (L("arp_ui_toggled") .. " (" .. state.last_toggle_reason .. ")")
	local col = state.ice_blast_active and Color(110, 210, 255, 255) or Color(255, 120, 90, 255)
	local sz = R.text_size(R.f_bold, 12, txt)
	local px, py = sp.x - sz.x * 0.5, sp.y + 8
	Render.FilledRect(Vec2(px - 6, py - 2), Vec2(px + sz.x + 6, py + sz.y + 3), Color(14, 16, 22, 200), 5)
	Render.Text(R.f_bold, 12, txt, Vec2(px, py), col)
end

function R.draw_update_card(scr)
	R.upd_btns = {}
	if not state.upd.card_open and not state.upd.changelog_open then return end

	local w, h = 360, 210
	local x = math.floor((scr.x - w) * 0.5)
	local y = math.floor(scr.y * 0.16)
	Render.FilledRect(Vec2(x, y), Vec2(x + w, y + h), Color(16, 19, 27, 242), 12)
	Render.Rect(Vec2(x, y), Vec2(x + w, y + h), Color(255, 105, 90, 180), 12, Enum.DrawFlags.None, 1.5)

	local title = state.upd.changelog_open and (L("arp_upd_changelog") .. " — " .. K.VERSION)
		or (L("arp_ui_upd_title") .. " (" .. tostring(state.upd.remote_ver or K.VERSION) .. ")")
	Render.Text(R.f_bold, 15, title, Vec2(x + 16, y + 14), Color(255, 125, 105, 255))

	local lang = loc.GetLanguage()
	local lines = state.upd.changelog_open and (K.CHANGELOG[lang] or K.CHANGELOG.en)
		or (state.upd.remote_changelog or K.CHANGELOG[lang] or K.CHANGELOG.en)
	local cy = y + 44
	for i = 1, math.min(3, #lines) do
		local t = "• " .. tostring(lines[i]):sub(1, 92)
		Render.Text(R.f_reg, 12, t, Vec2(x + 16, cy), Color(225, 232, 245, 240))
		cy = cy + 20
	end

	local status_str = ""
	if state.upd.status == "installed" then status_str = L("arp_ui_upd_installed")
	elseif state.upd.status == "error" then status_str = L("arp_ui_upd_err") .. ": " .. tostring(state.upd.err)
	elseif state.upd.status == "checking" then status_str = L("arp_ui_upd_checking") end
	if status_str ~= "" then
		Render.Text(R.f_bold, 12, status_str, Vec2(x + 16, y + h - 66), Color(120, 235, 150, 255))
	end

	local by = y + h - 42
	if state.upd.card_open and state.upd.status == "available" then
		local b1 = { x = x + 16, y = by, w = 130, h = 28, act = "install" }
		local b2 = { x = x + 158, y = by, w = 100, h = 28, act = "close" }
		Render.FilledRect(Vec2(b1.x, b1.y), Vec2(b1.x + b1.w, b1.y + b1.h), Color(235, 85, 75, 235), 7)
		Render.Text(R.f_bold, 12, L("arp_ui_upd_btn_install"), Vec2(b1.x + 28, b1.y + 7), Color(255, 255, 255, 255))
		Render.FilledRect(Vec2(b2.x, b2.y), Vec2(b2.x + b2.w, b2.y + b2.h), Color(45, 52, 68, 220), 7)
		Render.Text(R.f_bold, 12, L("arp_ui_upd_btn_later"), Vec2(b2.x + 26, b2.y + 7), Color(220, 228, 242, 255))
		R.upd_btns = { b1, b2 }
	else
		local b1 = { x = x + w - 116, y = by, w = 100, h = 28, act = "close" }
		Render.FilledRect(Vec2(b1.x, b1.y), Vec2(b1.x + b1.w, b1.y + b1.h), Color(45, 52, 68, 220), 7)
		Render.Text(R.f_bold, 12, L("arp_ui_upd_btn_close"), Vec2(b1.x + 24, b1.y + 7), Color(220, 228, 242, 255))
		R.upd_btns = { b1 }
	end
end

-- ============================================================================
-- Umbrella Script Callbacks
-- ============================================================================
local script = {}

function script.OnUpdate()
	local now = H.now()

	-- Periodic background update check (in menu or every 5 min)
	if ui.upd_mode:Get() ~= 2 and (now - state.upd.last_check_at) >= K.UPD_CHECK_SEC then
		H.upd_check(false)
	end

	if not ui.enable:Get() then return end
	if not Engine.IsInGame() then return end
	if GameRules and type(GameRules.IsPaused) == "function" and GameRules.IsPaused() then return end

	local me = Heroes.GetLocal()
	if not me then return end

	-- Demo / replay reset guard
	if state.last_game_time and (now + 5.0) < state.last_game_time then
		state.projs = {}
		state.linear_projs = {}
		state.cast_threats = {}
		state.toggle_fsm = nil
		state.last_hp = nil
	end
	state.last_game_time = now

	if not Entity.IsAlive(me) then
		state.toggle_fsm = nil
		state.projs = {}
		state.cast_threats = {}
		state.last_hp = nil
		state.manual_pending_until = 0
		return
	end

	H.check_builtin_conflict(now)

	local armlet = H.get_armlet(me)
	if not armlet then
		state.toggle_fsm = nil
		return
	end

	H.run_armlet_logic(me, armlet, now)
end

function script.OnDraw()
	local scr = Render.ScreenSize()
	R.ensure_fonts()
	R.draw_update_card(scr)

	if not ui.enable:Get() or not Engine.IsInGame() then return end
	local me = Heroes.GetLocal()
	if not me or not Entity.IsAlive(me) then return end
	local armlet = H.get_armlet(me)
	if not armlet then return end

	local now = H.now()
	R.draw_hud_pill(me, armlet, scr, now)
	R.draw_world_tag(me, now)
end

function script.OnKeyEvent(data)
	if not data or data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN and #R.upd_btns > 0 then
		local mx, my = Input.GetCursorPos()
		for i = 1, #R.upd_btns do
			local b = R.upd_btns[i]
			if mx >= b.x and mx <= (b.x + b.w) and my >= b.y and my <= (b.y + b.h) then
				if b.act == "install" then
					H.upd_install()
				else
					state.upd.card_open = false
					state.upd.changelog_open = false
				end
				return false
			end
		end
	end
	return true
end

function script.OnProjectile(data)
	if not ui.enable:Get() or not ui.proj_sync:Get() or not data then return end
	local me = Heroes.GetLocal()
	if not me or not Entity.IsAlive(me) then return end
	if not H.same_entity(data.target, me) then return end
	if data.source and Entity.IsSameTeam(me, data.source) then return end

	local now = H.now()
	local mp = Entity.GetAbsOrigin(me)
	local src = data.source
	local src_pos = (src and Entity.IsEntity(src)) and Entity.GetAbsOrigin(src) or nil
	local speed = (data.moveSpeed and data.moveSpeed > 0) and data.moveSpeed or 1000
	local dist = (src_pos and mp) and H.dist2d(src_pos, mp) or 600
	local impact_at = now + (dist / speed)
	if data.maxImpactTime and data.maxImpactTime > now and (data.maxImpactTime - now) < 6.0 then
		impact_at = math.min(impact_at, data.maxImpactTime)
	end

	local dmg = 90
	if data.isAttack then
		local raw = (src and Entity.IsNPC(src) and NPC.GetTrueMaximumDamage and NPC.GetTrueMaximumDamage(src)) or 80
		if src and Entity.IsNPC(src) and NPC.IsIllusion(src) then raw = raw * 0.38 end
		dmg = H.mitigate(me, raw, "phys")
	else
		local nm = (data.name or data.fullName or ""):lower()
		local matched = nil
		for k, info in pairs(K.PROJ_SPELL_DMG) do
			if nm:find(k, 1, true) then
				matched = info
				break
			end
		end
		if matched then
			dmg = H.mitigate(me, matched.dmg, matched.kind)
		else
			dmg = H.mitigate(me, 260, "magic")
		end
	end

	local key = data.handle or ("p_" .. tostring(now) .. "_" .. tostring(speed))
	state.projs[key] = {
		source = src,
		cur_pos = src_pos,
		speed = speed,
		dmg = dmg,
		is_attack = data.isAttack == true,
		created_at = now,
		last_t = now,
		impact_at = impact_at,
	}
end

function script.OnProjectileDestroy(data)
	if data and data.handle then
		state.projs[data.handle] = nil
	end
end

function script.OnLinearProjectileCreate(data)
	if not ui.enable:Get() or not ui.proj_sync:Get() or not data then return end
	local me = Heroes.GetLocal()
	if not me or not Entity.IsAlive(me) then return end
	if data.source and Entity.IsSameTeam(me, data.source) then return end
	if not data.origin or not data.velocity then return end
	local vlen = data.velocity:Length2D()
	if vlen < 150 then return end
	local dist = (data.distance and data.distance > 0) and data.distance or 1400
	local key = data.handle or ("lp_" .. tostring(H.now()) .. "_" .. tostring(vlen))
	state.linear_projs[key] = {
		origin = data.origin,
		dir = Vector(data.velocity.x / vlen, data.velocity.y / vlen, 0),
		speed = vlen,
		dist = dist,
		radius = math.max(90, math.min(200, (data.fowRadius or 120) * 0.45)),
		created_at = H.now(),
		max_life = dist / vlen,
	}
end

function script.OnLinearProjectileDestroy(data)
	if data and data.handle then
		state.linear_projs[data.handle] = nil
	end
end

return script
