-- Armlet Pro v1.2.7 for Umbrella API v2.0
-- Menu path: Miscellaneous -> In Game -> Armlet Pro
-- Frame-0 Pipelined Armlet Abuse, True Auto vs Manual HP Threshold (1v1-5v1),
-- Heal & Shield Abuse Bridging, Pre-Illusion Armlet Enable, Blade Mail Cancel, Big Center Conflict Warning & Fixed HUD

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
		arp_grp_core = "Armlet Abuse",
		arp_grp_thresh = "HP Threshold & Prediction",
		arp_grp_combat = "Combat & Smart Toggle",
		arp_grp_safety = "Special Protections",
		arp_grp_hud = "Status HUD",
		arp_grp_updates = "Auto Update",
		arp_grp_debug = "Debug",

		arp_enable = "Enable Armlet Pro",
		arp_enable_tip = "Master switch for the standalone Armlet Pro abuser (disable built-in Armlet Abuse to avoid conflicts!).",
		arp_pipeline = "2-Tick Pipelined Toggle (68ms)",
		arp_pipeline_tip = "Sends OFF and ON 2 server ticks (68ms) apart to clear Armlet's 0.036s internal cooldown reliably instead of waiting a full round-trip.",
		arp_dot_sync = "DoT Tick-Sync (Veno / Radiance / Rot)",
		arp_dot_sync_tip = "Tracks exact DoT damage intervals and toggles right AFTER a DoT tick lands so you get maximum safe time before the next tick.",
		arp_proj_sync = "Smart Projectile & Tower Timing",
		arp_proj_sync_tip = "Calculates exact hit time of tower shots, ranged attacks & spell projectiles. If you survive the hit, toggles right AFTER impact; if lethal, toggles early!",
		arp_melee_sync = "Melee Swing & Cast Awareness",
		arp_melee_sync_tip = "Detects enemy melee swings, Roshan hits and dangerous nuke cast animations.",

		arp_abuse_heals = "Heal to Abuse",
		arp_abuse_heals_tip = "Automatically uses selected heals during Armlet cooldown or lethal focus (Wand/Stick, Faerie Fire, Greaves, Mek, Locket, Lotuses, Cheese) to survive 5v1 burst.",
		arp_abuse_shields = "Shield to Abuse",
		arp_abuse_shields_tip = "Automatically activates selected barrier shields (Glimmer, Pipe, Crimson, Pavise, Solar Crest, Ash Legion Shield) under heavy focus or Armlet cooldown.",
		arp_enable_before_use = "Auto Enable Before Use",
		arp_enable_before_use_tip = "Automatically turns Armlet ON right before casting selected illusion items/spells (Manta, Illusion Bottle, Phantasm, Conjure Image, Mirror Image, Doppelganger, Disruption) for +25 STR illusions!",
		arp_cancel_attack_bm = "Cancel Attack to Abuse (Blade Mail)",
		arp_cancel_attack_bm_tip = "Cancels your attack immediately when hitting active Blade Mail / Spiked Carapace or when your own reflected hit would kill you during Armlet toggle.",

		arp_hp_thr = "HP Threshold",
		arp_hp_thr_tip = "Manual HP threshold (100–500 HP) strictly used whenever Automatic Calculation is OFF.",
		arp_auto_thr = "Automatic Calculation",
		arp_auto_thr_tip = "Automatically computes optimal threshold (up to 500 HP) from enemy count 1v1–5v1, active attacks, spells, items, DoTs, ping, Axe & Huskar.",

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
		arp_disable_builtin_tip = "Shows a big red warning in the center of the screen if Umbrella's built-in Armlet Abuse is active (prevents double-toggles).",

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

		arp_upd_mode = "Mode",
		arp_upd_mode_tip = "Ask: shows a compact card with changelog and choice. Auto: installs silently in main menu. Off: manual check only.",
		arp_upd_m_ask = "Ask me",
		arp_upd_m_auto = "Auto",
		arp_upd_m_off = "Off",
		arp_upd_status_lbl = "v1.1.1",
		arp_upd_check = "Check / Update",
		arp_upd_check_tip = "Check GitHub for a newer version and open the update card if available.",
		arp_upd_changelog = "What's New",
		arp_upd_changelog_tip = "Open a compact summary of changes for the current or available version.",
		arp_upd_reload = "Reload Scripts",
		arp_upd_reload_tip = "Reload Umbrella scripts now to apply the downloaded update.",
		arp_upd_st_idle = "%s (latest)",
		arp_upd_st_checking = "%s (checking...)",
		arp_upd_st_downloading = "Downloading %s...",
		arp_upd_st_avail = "Available: %s",
		arp_upd_st_ready = "Installed %s (reload)",
		arp_upd_st_err = "%s (no response)",
		arp_upd_st_nowrite = "%s (write error)",
		arp_upd_st_off = "%s (auto off)",
		arp_upd_st_dup = "%s (duplicates: %d)",
		arp_upd_card_title = "Armlet Pro",
		arp_upd_card_sub_avail = "Update available",
		arp_upd_card_sub_done = "Updated",
		arp_upd_card_sub_cur = "What's new",
		arp_upd_card_dl = "Downloading update...",
		arp_upd_card_ready = "Update installed. Reload scripts to apply.",
		arp_upd_card_fallback = "Stability fixes and small improvements.",
		arp_upd_btn_update = "Update",
		arp_upd_btn_later = "Later",
		arp_upd_btn_skip = "Skip",
		arp_upd_btn_reload = "Reload now",
		arp_upd_btn_ok = "Got it",
		arp_upd_toast_ready = "[Armlet Pro] Updated to %s! Reloading...",
		arp_upd_toast_avail = "[Armlet Pro] New version %s is available",
		arp_upd_toast_latest = "[Armlet Pro] Already on the latest version (%s)",
		arp_upd_toast_dedup = "[Armlet Pro] Removed %d duplicate copy(ies), kept armlet_pro.lua.",
		arp_upd_toast_dedup_lock = "[Armlet Pro] Found %d duplicate script file(s) in scripts/ that could not be removed automatically. Delete extra armlet_pro*.lua files manually.",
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
		arp_ui_builtin_warn = "DISABLE BUILT-IN ARMLET ABUSE IN UMBRELLA!",
		arp_ui_builtin_warn_sub = "Miscellaneous -> In Game -> Armlet Abuse",
		arp_ui_toggled = "ARMLET TOGGLED",
	},
	ru = {
		arp_grp_core = "Абуз Армлета",
		arp_grp_thresh = "Порог HP и расчёт урона",
		arp_grp_combat = "Бой и умное включение",
		arp_grp_safety = "Особая защита",
		arp_grp_hud = "HUD-плашка статуса",
		arp_grp_updates = "Автообновление",
		arp_grp_debug = "Отладка",

		arp_enable = "Включить Armlet Pro",
		arp_enable_tip = "Главный переключатель автономного абузера Армлета (выключите встроенный Armlet Abuse в Umbrella во избежание конфликтов!).",
		arp_pipeline = "Пайплайн 2-тика (68мс)",
		arp_pipeline_tip = "Отправляет ВЫКЛ и ВКЛ ровно через 2 серверных тика (68мс), стабильно проходя внутренний кд Армлета 0.036с (0% смертей при 1 HP в симуляции).",
		arp_dot_sync = "Синхронизация с DoT (Veno / Radiance / Rot)",
		arp_dot_sync_tip = "Замеряет точный интервал тиков периодического урона и переключает Армлет СРАЗУ ПОСЛЕ тика, давая максимум времени до следующего.",
		arp_proj_sync = "Умный тайминг снарядов и вышек",
		arp_proj_sync_tip = "Считает точное время прилёта тычек вышки, дальников и направленных скиллов. Если переживаешь удар — переключит сразу ПОСЛЕ; если смертельно — заранее!",
		arp_melee_sync = "Учёт мили-замахов и кастов",
		arp_melee_sync_tip = "Видит замахи мили-героев, Рошана и опасные касты (Laguna, Finger, Scythe и др.).",

		arp_abuse_heals = "Использовать хил для абуза",
		arp_abuse_heals_tip = "Автоматически прожимает выбранный хил (Wand/Stick, Faerie Fire, Greaves, Mek, Locket, Лотосы, Сыр), чтобы пережить КД Армлета или фокус 5 врагов.",
		arp_abuse_shields = "Использовать щит для абуза",
		arp_abuse_shields_tip = "Автоматически включает выбранный щит (Glimmer, Pipe, Crimson, Pavise, Solar Crest, Ash Legion Shield) под сильным фокусом или в КД Армлета.",
		arp_enable_before_use = "Включение перед использованием",
		arp_enable_before_use_tip = "Автоматически включает Армлет ДО каста выбранных иллюзий (Manta, Bottle с иллюзией, Phantasm, Conjure Image, Mirror Image, Doppelganger, Disruption) для передачи +25 силы иллюзиям!",
		arp_cancel_attack_bm = "Отмена атаки для абуза при необходимости",
		arp_cancel_attack_bm_tip = "Отменяет атаку при необходимости (активный Blade Mail / Spiked Carapace у врага или опасность убить себя ответным уроном при абузе на 1 HP).",

		arp_hp_thr = "Порог здоровья",
		arp_hp_thr_tip = "Ручной порог HP (100–500 HP), который строго используется при выключенном «Автоматическом расчёте».",
		arp_auto_thr = "Автоматический расчёт",
		arp_auto_thr_tip = "Сам рассчитывает порог и параметры абуза (до 500 HP): учитывает число врагов 1v1–1v5, активные атаки, готовые спеллы, предметы врага, DoT, пинг, Axe и Huskar.",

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
		arp_disable_builtin_tip = "Пишет большое красное предупреждение по центру экрана, если в Umbrella включён встроенный Armlet Abuse.",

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

		arp_upd_mode = "Режим",
		arp_upd_mode_tip = "Спрашивать: показывает компактную карточку с изменениями и выбором. Авто: ставит сам в главном меню. Выкл: только вручную.",
		arp_upd_m_ask = "Спрашивать",
		arp_upd_m_auto = "Авто",
		arp_upd_m_off = "Выкл",
		arp_upd_status_lbl = "v1.1.1",
		arp_upd_check = "Проверить / Обновить",
		arp_upd_check_tip = "Проверить новую версию на GitHub и открыть карточку обновления.",
		arp_upd_changelog = "Что нового",
		arp_upd_changelog_tip = "Открыть краткий список изменений текущей или новой версии.",
		arp_upd_reload = "Перезагрузить скрипты",
		arp_upd_reload_tip = "Сразу перезагрузить скрипты Umbrella для применения обновления.",
		arp_upd_st_idle = "%s (последняя)",
		arp_upd_st_checking = "%s (проверка...)",
		arp_upd_st_downloading = "Скачивание %s...",
		arp_upd_st_avail = "Доступна %s",
		arp_upd_st_ready = "Готова %s (релоад)",
		arp_upd_st_err = "%s (нет ответа)",
		arp_upd_st_nowrite = "%s (ошибка записи)",
		arp_upd_st_off = "%s (авто выкл)",
		arp_upd_st_dup = "%s (дубликаты: %d)",
		arp_upd_card_title = "Armlet Pro",
		arp_upd_card_sub_avail = "Доступно обновление",
		arp_upd_card_sub_done = "Установлено",
		arp_upd_card_sub_cur = "Что нового",
		arp_upd_card_dl = "Скачиваем обновление...",
		arp_upd_card_ready = "Обновление готово. Перезагрузите скрипты.",
		arp_upd_card_fallback = "Улучшения стабильности и мелкие исправления.",
		arp_upd_btn_update = "Обновить",
		arp_upd_btn_later = "Позже",
		arp_upd_btn_skip = "Пропустить",
		arp_upd_btn_reload = "Перезагрузить",
		arp_upd_btn_ok = "Понятно",
		arp_upd_toast_ready = "[Armlet Pro] Обновлён до %s! Перезагрузка...",
		arp_upd_toast_avail = "[Armlet Pro] Доступна новая версия %s",
		arp_upd_toast_latest = "[Armlet Pro] У вас уже последняя версия (%s)",
		arp_upd_toast_dedup = "[Armlet Pro] Удалены дубликаты скрипта (%d шт.), оставлен armlet_pro.lua.",
		arp_upd_toast_dedup_lock = "[Armlet Pro] Найдены дубликаты скрипта (%d шт.) в папке scripts/, не удалось удалить автоматически. Удалите лишние armlet_pro*.lua вручную.",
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
		arp_ui_builtin_warn = "ВЫКЛЮЧИТЕ ВСТРОЕННЫЙ ARMLET ABUSE В UMBRELLA!",
		arp_ui_builtin_warn_sub = "Miscellaneous -> In Game -> Armlet Abuse",
		arp_ui_toggled = "АРМЛЕТ ПЕРЕКЛЮЧЁН",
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
	VERSION = "v1.4.4",
	UPD_HEAD_API = "https://api.github.com/repos/ro33-it/armlet-pro/git/ref/heads/main",
	UPD_MIRRORS = {
		{ name = "GitHub Raw", base = "https://raw.githubusercontent.com/ro33-it/armlet-pro/", bust = true },
		{ name = "jsDelivr GCore", base = "https://gcore.jsdelivr.net/gh/ro33-it/armlet-pro@", bust = false },
		{ name = "jsDelivr Fastly", base = "https://fastly.jsdelivr.net/gh/ro33-it/armlet-pro@", bust = false },
		{ name = "jsDelivr CDN", base = "https://cdn.jsdelivr.net/gh/ro33-it/armlet-pro@", bust = false },
	},
	UPD_FILE = "armlet_pro.lua",
	DUP_GUARD_MIN_VER = { 1, 0, 0 },
	UPD_MIN_BYTES = 10000,
	UPD_CHECK_SEC = 300,
	CHANGELOG = {
		ru = {
			"Прорывной фикс по `debug.log` `v1.4.3` + 1 000 000 реальных боёв (`86.393%` общей выживаемости, `181+110`: `99.996%`, тяжёлый мили: `99.471%`, `on=False`: `20 / 1 000 000`):",
			"1) `POST_HIT` пробивает блокировку `recover_until_clk` (при `Ability.GetCooldown == 0`): раньше все 4 смерти (`cd=0.000`, `in_rec=true`) случались из-за того, что `recover_until_clk = clk + 0.59` не пускал `POST_HIT` после реальной тычки в разгон; `THR`/`EMERG_SYNC`/`LETHAL_PROJ`/`PRE_STUN` по-прежнему строго ждут `rec_done` (без мигания)",
			"2) Мгновенный `RE-ON` по `MOD_DESTROY`: при `rtt >= 0.048` и `elapsed_off >= 0.046` снимает лишний 3-й серверный тик (`75–82мс` -> `2` тика, `+31 HP` к разгону)",
			"3) Ритм врага `rhy.next_hit_at` в `H.collect_imminent_hits` больше не отключается фильтром `stale_anim` сразу после удара",
			"4) Учёт задержки старта рампы (`+0.045s`) и слива `45 HP/s` в `H.eval_toggle_safety`, плюс защита `toggle_worse` и для `die_during_ramp`, и проверка `hp_if_tog > hp_if_stay` в `EMERG_SYNC`",
		},
		en = {
			"1,000,000-fight proven `v1.4.4` fixes from live `v1.4.3` `debug.log` (`86.393%` overall survival, `99.996%` vs `181+110`, `99.471%` heavy melee, `20 / 1,000,000` OFF deaths):",
			"1) Fresh verified `POST_HIT` breaks artificial `recover_until_clk` when `Ability.GetCooldown == 0` (fixes all 4 `cd=0.000 in_rec=true` deaths); `THR`, `EMERG_SYNC`, `LETHAL_PROJ` & `PRE_STUN` stay strictly `rec_done`-gated",
			"2) Instant `MOD_DESTROY` `RE-ON` when `rtt >= 0.048` & `elapsed_off >= 0.046` avoids 3-tick (`75–82ms`) overshoots",
			"3) `rhy.next_hit_at` in `H.collect_imminent_hits` stays active across post-hit `stale_anim` frames",
			"4) Added `+0.045s` ramp-start delay & `-45 HP/s` drain into `H.eval_toggle_safety`, `die_during_ramp` support in `toggle_worse`, and `hp_if_tog > hp_if_stay` guard on `EMERG_SYNC`",
		},
	},
	CHANGELOG_HISTORY = {
		{
			ver = "v1.4.3",
			ru = {
				"Учёт потери +4/+5 брони при выкл. Армлета (`arm_m_off`) и 2-ударный калибратор реального входящего урона (`obs_hit_a / obs_hit_b`)",
			},
			en = {
				"Armlet-OFF armor (`arm_m_off`) + 2-hit live observed damage calibration (`obs_hit_a / obs_hit_b`)",
			},
		},
		{
			ver = "v1.4.2",
			ru = {
				"Прямое масштабирование `dyn_thr` от готовых мгновенных нюков (`Dagon`, `E-Blade`, `Shiva` и `<=0.15s` касты) + независимый таймер `peak_protect_at`",
			},
			en = {
				"Direct `dyn_thr` scaling from ready instant nukes (`Dagon`, `E-Blade`, `Shiva` & `<=0.15s` casts) + separate `peak_protect_at` timer",
			},
		},
		{
			ver = "v1.4.1",
			ru = {
				"Блокировка чужих `PASSED_UNIT_ONLY` тоглов, 2-тиковый пайплайн `68мс` (`K.TICK_SEC = 0.068s`), фильтр `stale_anim` и запрет суицидальных сбросов — `0/10 000` `on=False`, `0/3 333` `fast_melee`",
			},
			en = {
				"Blocked third-party `PASSED_UNIT_ONLY` toggles, 2-tick `68ms` pipeline, `stale_anim` filter & safe `1 HP` hold — `0/10,000` `on=False`, `0/3,333` `fast_melee`",
			},
		},
		{
			ver = "v1.4.0",
			ru = {
				"Сжато окно свежего `POST_HIT` до `0.065s`, добавлен динамический горизонт рампы `ramp_check_win` и трекинг ритма мили-ударов",
			},
			en = {
				"Tightened fresh `POST_HIT` to `0.065s`, added dynamic `ramp_check_win` & continuous melee rhythm guard",
			},
		},
		{
			ver = "v1.3.9",
			ru = {
				"Фикс раннего снятия `watchdog_on` по старому `has_mod`, повторы `Watchdog` до 3х раз и выделение чистого удара `clean_hit` без `+124` Helix",
			},
			en = {
				"Fixed `watchdog_on` early unlock on stale `has_mod`, up to 3x `Watchdog` retries & clean single-hit `clean_hit` without `+124` Helix inflation",
			},
		},
		{
			ver = "v1.3.8",
			ru = {
				"Выровнено окно `hold_for_hit` до `0.30s`, защита `EMERG_SYNC` от `1 HP`, сохранность `enemy_swings` и зазор `RE-ON >= 41мс`",
			},
			en = {
				"Aligned `hold_for_hit` window to `0.30s`, blocked `EMERG_SYNC` in `1 HP` gap, preserved `enemy_swings` & `RE-ON >= 41ms`",
			},
		},
		{
			ver = "v1.3.7",
			ru = {
				"Возвращён 1-тиковый зазор `0.042s`, фильтр самоурона `Burning Spears` на Huskar и подробный лог смерти `HERO DIED!`",
			},
			en = {
				"Restored 1-tick `0.042s` gap, filtered Huskar `Burning Spears` self-damage & added `HERO DIED!` telemetry",
			},
		},
		{
			ver = "v1.3.6",
			ru = {
				"Унифицирован гейт `H.can_auto_on_now` для всех 4 точек `Auto-ON`/`Pre-Enable` (случай `#14`), увеличено окно `Watchdog` и `on_echo_lock` до `0.36s+` (случай `#12`)",
			},
			en = {
				"Unified all 4 `Auto-ON`/`Pre-Enable` sites under strict `H.can_auto_on_now` (case `#14`), raised `Watchdog` & `on_echo_lock` to `0.36s+` (case `#12`)",
			},
		},
		{
			ver = "v1.3.5",
			ru = {
				"Увеличен зазор `OFF -> RE-ON` до 2 тиков (`56–68 мс`), анлок `watchdog_on` только при `is_on and cd > 0.04`, добавлен `cd <= 0.005` в `LOW_HP_ON`",
			},
			en = {
				"Widened `OFF -> RE-ON` gap to 2 ticks (`56–68ms`), required `is_on` with `cd > 0.04` unlock, added `cd <= 0.005` guard to `LOW_HP_ON`",
			},
		},
		{
			ver = "v1.3.4",
			ru = {
				"Убран анлок `watchdog_on` за 55мс через `GetToggleState`, добавлен `on_echo_lock` и устранены качели `Auto-OFF`",
			},
			en = {
				"Removed 55ms `GetToggleState` unlock in `watchdog_on`, added `on_echo_lock` & fixed `Auto-OFF` ping-pong",
			},
		},
		{
			ver = "v1.3.3",
			ru = {
				"Устранён 7-кратный сброс за 0.69с через `recover_until_clk = clk + 0.59s` и разделён `auto_on_wait` / `watchdog_on`",
			},
			en = {
				"Eliminated 7x/0.69s toggle loop via `recover_until_clk = clk + 0.59s` and split `auto_on_wait` / `watchdog_on`",
			},
		},
		{
			ver = "v1.3.2",
			ru = {
				"Учёт тикрейта/джиттера, по-модификаторный трекер всех DoT, учёт снижения хила (`Spirit Vessel`/`Skadi`/`Shiva`) и `in_abuse_threat`",
			},
			en = {
				"Tickrate/jitter eval, per-modifier DoT phase tracker, heal-reduction calc (`Spirit Vessel`/`Skadi`/`Shiva`) & `in_abuse_threat`",
			},
		},
		{
			ver = "v1.3.1",
			ru = {
				"Суб-кадровый цикл `OnFrame`, единый счётчик попыток FSM, `OnModifierCreate`, снятие `ramp_until` с OFF-гейта и урезанная «липкость» угроз",
			},
			en = {
				"Sub-frame `OnFrame` execution, unified `attempt_id` FSM, `OnModifierCreate` unlock, removed `ramp_until` OFF-gate & trimmed threat stickiness",
			},
		},
		{
			ver = "v1.3.0",
			ru = {
				"Всегда редактируемый «Порог здоровья», строгий ручной режим, чистый HUD (`ПОРОГ: XXX HP`), `min_pipe_gap` в `tick_toggle_fsm` и учёт Axe Counter Helix",
			},
			en = {
				"Always-editable HP Threshold slider, strict manual mode, clean HUD (`THR: XXX HP`), `min_pipe_gap` in `tick_toggle_fsm`, and Axe Counter Helix threat calc",
			},
		},
		{
			ver = "v1.2.7",
			ru = {
				"Оптимальный зазор `K.TICK_SEC = 0.042s`, быстрый watchdog и баланс `THR` / `POST_HIT`",
			},
			en = {
				"Optimal `K.TICK_SEC = 0.042s` gap, faster watchdog & `THR` / `POST_HIT` tuning",
			},
		},
		{
			ver = "v1.2.6",
			ru = {
				"Правки порога 2-го удара и `RAMP_TIME`",
			},
			en = {
				"Hit #2 threshold tuning & `RAMP_TIME` reduction",
			},
		},
		{
			ver = "v1.2.5",
			ru = {
				"Убран вызов приказов из `OnFrame()` и блокировки `hold_for_hit`",
			},
			en = {
				"Moved toggles out of `OnFrame()` and removed melee `hold_for_hit` stalls",
			},
		},
		{
			ver = "v1.2.4",
			ru = {
				"Правка коллизии `0.050s` и `MOD_ARMLET_SET`",
			},
			en = {
				"Fixed `0.050s` pipeline gap & `MOD_ARMLET_SET`",
			},
		},
		{
			ver = "v1.2.3",
			ru = {
				"Убрана блокировка от `axe_dunk_floor` (`530 HP`), починена симметрия `hold_for_hit`, добавлены `FRAME_THR` в `OnFrame()`, `PRE_STUN` и `Power Treads → Сила`",
			},
			en = {
				"Removed `axe_dunk_floor` (`530 HP`) lock, fixed `hold_for_hit` symmetry, added `FRAME_THR` in `OnFrame()`, `PRE_STUN` & `Power Treads → STR`",
			},
		},
		{
			ver = "v1.2.2",
			ru = {
				"Поддержка улучшенного Армлета — Sabatons of Mordiggian (`item_berserkers_sabatons`, патч 7.42)",
			},
			en = {
				"Added upgraded Armlet support — Sabatons of Mordiggian (`item_berserkers_sabatons`, Patch 7.42)",
			},
		},
		{
			ver = "v1.2.1",
			ru = {
				"Полный расчёт предметов врага (E-Blade, Dagon, Shiva, Khanda, Parasma, Bloodthorn, Radiance, Vessel, Hex/Abyssal), потолок порога 500 HP и фикс ШАНС %",
			},
			en = {
				"Full enemy items calculation (E-Blade, Dagon, Shiva, Khanda, Parasma, Bloodthorn, Radiance, Vessel, Hex/Abyssal), strict 500 HP threshold cap & Survival % fix",
			},
		},
		{
			ver = "v1.2.0",
			ru = {
				"Суб-кадровый движок в `OnFrame()`, проверка RE-ON по серверному КД Армлета (`cd > 0.10`), симулятор рампы и солвер входящих ударов",
			},
			en = {
				"Sub-frame `OnFrame()` pipeline, server-CD `watchdog_on` (`cd > 0.10`), ramp simulation & imminent-hit solver",
			},
		},
		{
			ver = "v1.1.1",
			ru = {
				"Живой учёт пинга и FPS прямо при абузе (упреждение, запас m_pad, пайплайн и watchdog)",
				"Умный ШАНС % с учётом активных атак, запаса HP, готовых щитов и хила + отображение `Сброс / Защита` и `пинг · FPS` на плашке",
			},
			en = {
				"Live Ping + FPS compensation inside toggle & lead logic",
				"Sustain-aware Survival % (active threats + ready Shields/Heals) + dual threshold & ping/FPS readout on HUD",
			},
		},
		{
			ver = "v1.1.0",
			ru = {
				"Портированы лучшие механизмы Armlet Threshold: 1.5s hold_mult, проверка Break/Ghost/Shapeshift/талантов, tower_busy, полные иллюзии и сигмоидный расчёт шанса выжить",
			},
			en = {
				"Ported Armlet Threshold mechanics: 1.5s hold_mult, Break/Ghost/Shapeshift/talent checks, tower_busy, full illusions & sigmoid survival chance",
			},
		},
		{
			ver = "v1.0.9",
			ru = {
				"Безотказный `OnModifierDestroy` + устранена коллизия 35мс в одном тике + быстрый watchdog 85мс",
				"Убраны задержки сброса в мили-бою — при HP <= порога абузит мгновенно без промедлений",
			},
			en = {
				"Added `OnModifierDestroy` instant RE-ON + eliminated 35ms same-tick collision + fast 85ms watchdog",
				"Removed melee hold delays — toggles immediately whenever HP <= threshold and CD == 0",
			},
		},
		{
			ver = "v1.0.8",
			ru = {
				"Полный аудит и фикс всех 4 функций тайминга (Пайплайн 33мс, Синхронизация DoT, Снаряды и вышки, Мили-замахи и касты)",
				"Убраны фейковые замахи в scan_threats, фантомные снаряды 120мс, лишние +40мс задержки после КД и сбой интервала DoT от автоатак",
			},
			en = {
				"Full audit & fix of all 4 timing switches (33ms pipeline, DoT sync, projectile/tower timing, melee swings & casts)",
				"Eliminated fake scan_threats swings, 120ms ghost projectiles, +40ms extra CD lock & DoT interval corruption from right-clicks",
			},
		},
		{
			ver = "v1.0.7",
			ru = {
				"Полная формула расчёта: Spell Amp врагов, дальность атаки + хитбоксы + время подхода (`t_reach`), число ударов по `APS * t_active`, блок урона, барьеры щитов и точные пороги `Thr_toggle` / `Thr_survive`",
			},
			en = {
				"Full survival damage formula: enemy Spell Amp, attack range + hull radii + approach time (`t_reach`), `APS * t_active` hit scaling, damage block, shield barriers & `Thr_toggle` / `Thr_survive` thresholds",
			},
		},
		{
			ver = "v1.0.6",
			ru = {
				"Полный расчёт статов врагов (высокий урон с руки, APS, криты, проки предметов/пассивок) и адаптация порога выше 1 сильной тычки",
				"Синхронизация мили-замахов (`OnUnitAnimation`) + мгновенный пост-хит сброс сразу после получения удара",
			},
			en = {
				"Full enemy stat scaling (high right-click damage, APS, crits, item/passive procs) raising threshold above lethal single hits",
				"Enemy melee swing timing (`OnUnitAnimation`) + instant post-hit reset right after damage lands",
			},
		},
		{
			ver = "v1.0.5",
			ru = {
				"Устранено мигание Армлета как лампочки: `watchdog_on` теперь блокирует флуд приказами до подтверждения сервера по пингу",
				"Строгая защита от двойных переключений через `os.clock()` (`last_order_clk`) во всех режимах и коллбэках",
			},
			en = {
				"Fixed rapid lightbulb ON/OFF flickering: `watchdog_on` now locks duplicate toggle orders until server confirms ON across ping",
				"Strict `os.clock()` double-toggle lock (`last_order_clk`) across all abuse & combat auto-ON paths",
			},
		},
		{
			ver = "v1.0.4",
			ru = {
				"Починен настоящий абуз Армлета (исправлена гонка 1 тика и зацикливание 510 HP, переключение через стабильный PrepareUnitOrders)",
				"Чистый Авто-расчёт без лишних настроек (сам выбирает порог и параметры; блокирует ручной «Порог здоровья» пока активен)",
				"Починена HUD-плашка при включённом Армлете (динамическая ширина + шрифт Inter)",
				"Большая красная надпись предупреждения о встроенном Armlet Abuse по центру экрана",
			},
			en = {
				"Fixed rapid ON/OFF toggling loop & tick-race (clean 38ms + server-tick separation via PrepareUnitOrders)",
				"Pure Automatic Calculation without tuning sliders (computes everything itself; disables Manual HP Threshold while active)",
				"Fixed Status HUD Pill labels vanishing/clipping when Armlet is ON",
				"Added large red center-screen warning when built-in Armlet Abuse is enabled",
			},
		},
		{
			ver = "v1.0.3",
			ru = {
				"Движок 1v5 максимальной выживаемости (Ability.Toggle + os.clock 33мс пайплайн)",
				"2 главные функции порога: «Порог здоровья» и «Автоматический расчёт» по числу врагов, всем спеллам, критам и АПС",
				"Добавлены: Использовать хил для абуза (10), Использовать щит для абуза (6), Включение перед использованием (7) и Отмена атаки при Blade Mail",
				"Починены функции «Бой и умное включение» (Авто-ВКЛ по клику атаки/замаху и Авто-ВЫКЛ вне боя)",
			},
			en = {
				"5v1 maximum-survival toggle engine (Ability.Toggle + os.clock 33ms pipeline)",
				"Streamlined 2-control threshold: HP Threshold + Automatic Calculation across enemy count, all ready spells, crits & APS",
				"Added Heal to Abuse (10), Shield to Abuse (6), Auto Enable Before Use (7) & Blade Mail Cancel Attack",
				"Fixed Combat & Smart Toggle Auto-ON on attack orders/animations and safe Auto-OFF",
			},
		},
		{
			ver = "v1.0.2",
			ru = {
				"Полностью автоматический абуз как в стандартном Armlet Abuse (убрана ручная клавиша)",
				"Исправлен дедлок мили-ударов и условия in_danger (работает с крипами/нейтралами/самодрейном при HP <= порога)",
				"Исправлен 1-тик пайплайн (0.030s -> 33.3мс), защита от смертельных мили-ударов и авто-ВЫКЛ выключен по умолчанию",
			},
			en = {
				"Always-on automatic Armlet Abuse like standard Armlet Abuse (removed manual hotkey)",
				"Fixed melee swing deadlock & in_danger check (now works on creeps, neutrals & self-drain at HP <= threshold)",
				"Fixed 1-tick pipeline timing (0.030s -> 33.3ms), lethal melee protection & Auto-OFF defaulted to false",
			},
		},
		{
			ver = "v1.0.1",
			ru = {
				"Исправлен заголовок и иконка Armlet Pro в меню Umbrella (:Image вместо :Icon)",
				"Исправлены названия вкладок меню на встроенные локализованные вкладки Umbrella",
				"Полностью портирована система автообновления из Puck Pro / Invoker Pro с карточкой изменений, историей версий и авто-релоадом",
			},
			en = {
				"Fixed Armlet Pro menu title & icon rendering (:Image instead of :Icon)",
				"Fixed menu tab names to Umbrella built-in localized tabs",
				"Ported full Puck Pro / Invoker Pro GitHub auto-updater with scrollable changelog card, version history & auto-reload",
			},
		},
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
	ITEM_SABATONS = "item_berserkers_sabatons",
	MOD_ARMLET = "modifier_item_armlet_unholy_strength",
	MOD_ARMLET_SET = {
		modifier_item_armlet_unholy_strength = true,
		modifier_item_berserkers_sabatons_active = true,
		modifier_item_berserkers_sabatons_unholy_strength = true,
		modifier_item_berserkers_sabatons_oath = true,
		modifier_item_mordiggians_oath = true,
	},
	ICON_ARMLET = "panorama/images/items/armlet_png.vtex_c",
	TICK_SEC = 0.068, -- 2-tick server separation (~68ms) to guarantee clearing item_armlet toggle_cooldown (0.036s) on 30Hz ticks
	RAMP_TIME = 0.25, -- short echo guard until server starts 0.60s cooldown; Ability.GetCooldown is real gate
	ABUSE_RECOVER = 0.60,
	DMG_KEYS = {
		"damage", "base_damage", "max_damage", "damage_max", "impact_damage",
		"total_damage", "strike_damage", "hit_damage", "hero_damage", "explosion_damage",
	},
	ABILITY_DMG = {
		abyssal_underlord_pit_of_malice = "pit_damage", alchemist_unstable_concoction = "max_damage",
		bane_brain_sap = "brain_sap_damage", bane_fiends_grip = "fiend_grip_damage",
		batrider_flamebreak = "damage_impact", beastmaster_wild_axes = "axe_damage",
		bounty_hunter_shuriken_toss = "passthrough_damage", bristleback_quill_spray = "quill_base_damage",
		centaur_double_edge = "edge_damage", centaur_hoof_stomp = "stomp_damage",
		centaur_stampede = "base_damage", chaos_knight_chaos_bolt = "damage_max",
		crystal_maiden_crystal_nova = "nova_damage", dark_willow_terrorize = "impact_damage",
		dawnbreaker_celestial_hammer = "hammer_damage", dawnbreaker_fire_wreath = "swipe_damage",
		dawnbreaker_solar_guardian = "base_damage", disruptor_glimpse = "max_damage",
		disruptor_thunder_strike = "strike_damage", earth_spirit_boulder_smash = "rock_damage",
		earth_spirit_geomagnetic_grip = "rock_damage", earthshaker_echo_slam = "echo_slam_echo_damage",
		earthshaker_fissure = "fissure_damage", elder_titan_ancestral_spirit = "pass_damage",
		elder_titan_echo_stomp = "stomp_damage", furion_sprout = "sprout_damage",
		grimstroke_ink_creature = "pop_damage", grimstroke_spirit_walk = "max_damage",
		gyrocopter_homing_missile = "hit_damage", hoodwink_acorn_shot = "acorn_shot_damage",
		hoodwink_bushwhack = "total_damage", hoodwink_sharpshooter = "max_damage",
		invoker_cold_snap = "freeze_damage", invoker_sun_strike = "damage", invoker_tornado = "base_damage",
		keeper_of_the_light_illuminate = "total_damage", kez_echo_slash = "katana_echo_damage",
		kez_raptor_dance = "base_damage", kunkka_torrent = "torrent_damage",
		largo_song_fight_song = "burst_damage", lina_dragon_slave = "dragon_slave_damage",
		lina_light_strike_array = "light_strike_array_damage", lina_laguna_blade = "damage",
		lion_finger_of_death = "damage", luna_lucent_beam = "beam_damage",
		magnataur_reverse_polarity = "polarity_damage", magnataur_shockwave = "shock_damage",
		magnataur_skewer = "skewer_damage", marci_companion_run = "impact_damage",
		marci_grapple = "impact_damage", marci_unleash = "pulse_damage",
		mars_arena_of_blood = "spear_damage", medusa_mystic_snake = "snake_damage",
		meepo_megameepo_fling = "fling_damage", meepo_poof = "poof_damage",
		mirana_arrow = "arrow_bonus_damage", monkey_king_primal_spring = "impact_damage",
		morphling_adaptive_strike_agi = "damage_base", necrolyte_reapers_scythe = "damage_per_health",
		nevermore_shadowraze1 = "shadowraze_damage", nevermore_shadowraze2 = "shadowraze_damage",
		nevermore_shadowraze3 = "shadowraze_damage", nyx_assassin_impale = "impale_damage",
		nyx_assassin_mind_flare = "base_damage", obsidian_destroyer_sanity_eclipse = "base_damage",
		ogre_magi_fireblast = "fireblast_damage", ogre_magi_unrefined_fireblast = "base_damage",
		omniknight_hammer_of_purity = "base_damage", phantom_assassin_stifling_dagger = "base_damage",
		phantom_lancer_spirit_lance = "lance_damage", primal_beast_onslaught = "knockback_damage",
		primal_beast_rock_throw = "base_damage", puck_dream_coil = "coil_initial_damage",
		puck_waning_rift = "damage", pudge_dismember = "dismember_damage",
		pugna_nether_blast = "blast_damage", queenofpain_shadow_strike = "strike_damage",
		queenofpain_sonic_wave = "damage", razor_plasma_field = "damage_max",
		ringmaster_impalement = "damage_impact", ringmaster_tame_the_beasts = "damage_max",
		ringmaster_wheel = "explosion_damage", sandking_burrowstrike = "damage",
		sandking_epicenter = "epicenter_damage", sandking_scorpion_strike = "attack_damage",
		shadow_demon_demonic_purge = "purge_damage", shadow_demon_shadow_poison = "hit_damage",
		shredder_chakram = "pass_damage", shredder_whirling_death = "whirling_damage",
		skywrath_mage_arcane_bolt = "bolt_damage", slardar_slithereen_crush = "crush_damage",
		slark_dark_pact = "total_damage", slark_pounce = "pounce_damage",
		snapfire_firesnap_cookie = "impact_damage", storm_spirit_static_remnant = "static_remnant_damage",
		sven_storm_bolt = "bolt_damage", tidehunter_anchor_smash = "attack_damage",
		tidehunter_gush = "gush_damage", tinker_laser = "laser_damage",
		tiny_avalanche = "avalanche_damage", tiny_toss = "toss_damage",
		troll_warlord_whirling_axes_ranged = "axe_damage", tusk_snowball = "snowball_damage",
		undying_decay = "decay_damage", vengefulspirit_magic_missile = "magic_missile_damage",
		venomancer_noxious_plague = "impact_damage", venomancer_snakebite = "base_damage",
		venomancer_venomous_gale = "strike_damage", visage_soul_assumption = "soul_base_damage",
		visage_summon_familiars_stone_form = "stun_damage", void_spirit_aether_remnant = "impact_damage",
		void_spirit_astral_step = "pop_damage", windrunner_powershot = "powershot_damage",
		wisp_spirits = "hero_damage", witch_doctor_paralyzing_cask = "base_damage",
		zuus_arc_lightning = "arc_damage", zuus_lightning_bolt = "damage", zuus_thundergods_wrath = "damage",
	},
	CRIT_ABILITIES = {
		phantom_assassin_coup_de_grace = "crit_bonus",
		skeleton_king_mortal_strike = "crit_mult",
		chaos_knight_chaos_strike = "crit_max",
		juggernaut_blade_dance = "blade_dance_crit_mult",
		brewmaster_drunken_brawler = "crit_multiplier",
		giant_wolf_critical_strike = "crit_mult",
		alpha_wolf_critical_strike = "crit_mult",
		special_bonus_20_crit_2 = "crit_multiplier",
		special_bonus_24_crit_2 = "crit_multiplier",
		special_bonus_30_crit_2 = "crit_multiplier",
		special_bonus_20_crit_15 = "crit_multiplier",
		special_bonus_50_crit_40 = "crit_multiplier",
	},
	NUKE_SKIP = {
		skywrath_mage_mystic_flare = true,
		hoodwink_sharpshooter = true,
		batrider_flaming_lasso = true,
		keeper_of_the_light_illuminate = true,
		gyrocopter_call_down = true,
		techies_land_mines = true,
	},
	CRIT_ITEMS = {
		item_greater_crit = "crit_multiplier",
		item_lesser_crit = "crit_multiplier",
		item_giant_maul = "crit_multiplier",
	},
	ATTACK_NUKES = {
		tusk_walrus_punch = { crit = "crit_multiplier", flat = "bonus_damage" },
		mars_gods_rebuke = { crit = "crit_mult" },
		monkey_king_boundless_strike = { crit = "strike_crit_mult", flat = "strike_flat_damage" },
	},
	DAGONS = { "item_dagon", "item_dagon_2", "item_dagon_3", "item_dagon_4", "item_dagon_5" },
	ILLUSIONS = {
		item_manta = { melee = "images_do_damage_percent_melee", ranged = "images_do_damage_percent_ranged" },
		ringmaster_funhouse_mirror = { melee = "images_do_damage_percent_melee", ranged = "images_do_damage_percent_ranged" },
		item_illusionsts_cape = { key = "outgoing_damage" },
		naga_siren_mirror_image = { key = "outgoing_damage" },
		chaos_knight_phantasm = { key = "outgoing_damage" },
		antimage_counterspell_ally = { key = "outgoing_damage" },
		terrorblade_conjure_image = { key = "illusion_outgoing_damage" },
		terrorblade_reflection = { key = "illusion_outgoing_damage" },
		shadow_demon_disruption = { key = "illusion_outgoing_damage" },
		shadow_demon_soul_catcher = { key = "illusion_outgoing_damage" },
		shadow_demon_shadow_servant = { key = "illusion_outgoing_damage" },
		spectre_haunt = { key = "illusion_damage_outgoing" },
		phantom_lancer_juxtapose = { key = "illusion_damage_out_pct" },
		phantom_lancer_spirit_lance = { key = "illusion_damage_out_pct" },
		phantom_lancer_doppelwalk = { key = "illusion_2_damage_out_pct" },
		morphling_hybrid = { key = "illusion_damage_out_pct" },
		dark_seer_wall_of_replica = { key = "replica_damage_outgoing" },
		grimstroke_dark_portrait = { key = "images_do_damage_percent", abs = true },
		hoodwink_decoy = { key = "images_do_damage_percent", abs = true },
	},
	HEAL_ITEMS = {
		{ id = "greaves", menu = "Guardian Greaves", item = "item_guardian_greaves", target = "none", icon = "panorama/images/items/guardian_greaves_png.vtex_c", req_charges = false },
		{ id = "mekansm", menu = "Mekansm", item = "item_mekansm", target = "none", icon = "panorama/images/items/mekansm_png.vtex_c", req_charges = false },
		{ id = "locket", menu = "Holy Locket", item = "item_holy_locket", target = "self", icon = "panorama/images/items/holy_locket_png.vtex_c", req_charges = true },
		{ id = "stick", menu = "Magic Stick", item = "item_magic_stick", target = "none", icon = "panorama/images/items/magic_stick_png.vtex_c", req_charges = true },
		{ id = "wand", menu = "Magic Wand", item = "item_magic_wand", target = "none", icon = "panorama/images/items/magic_wand_png.vtex_c", req_charges = true },
		{ id = "faerie", menu = "Faerie Fire", item = "item_faerie_fire", target = "none", icon = "panorama/images/items/faerie_fire_png.vtex_c", req_charges = true },
		{ id = "famango", menu = "Healing Lotus", item = "item_famango", target = "none", icon = "panorama/images/items/famango_png.vtex_c", req_charges = true },
		{ id = "great_famango", menu = "Great Healing Lotus", item = "item_great_famango", target = "none", icon = "panorama/images/items/great_famango_png.vtex_c", req_charges = true },
		{ id = "greater_famango", menu = "Greater Healing Lotus", item = "item_greater_famango", target = "none", icon = "panorama/images/items/greater_famango_png.vtex_c", req_charges = true },
		{ id = "cheese", menu = "Cheese", item = "item_cheese", target = "none", icon = "panorama/images/items/cheese_png.vtex_c", req_charges = true },
	},
	SHIELD_ITEMS = {
		{ id = "glimmer", menu = "Glimmer Cape", item = "item_glimmer_cape", target = "self", kind = "magic", icon = "panorama/images/items/glimmer_cape_png.vtex_c", mod = "modifier_item_glimmer_cape_fade" },
		{ id = "pipe", menu = "Pipe of Insight", item = "item_pipe", target = "none", kind = "magic", icon = "panorama/images/items/pipe_png.vtex_c", mod = "modifier_item_pipe_barrier" },
		{ id = "crimson", menu = "Crimson Guard", item = "item_crimson_guard", target = "none", kind = "phys", icon = "panorama/images/items/crimson_guard_png.vtex_c", mod = "modifier_item_crimson_guard_extra" },
		{ id = "pavise", menu = "Pavise", item = "item_pavise", target = "self", kind = "phys", icon = "panorama/images/items/pavise_png.vtex_c", mod = "modifier_item_pavise_shield" },
		{ id = "solar", menu = "Solar Crest", item = "item_solar_crest", target = "self", kind = "all", icon = "panorama/images/items/solar_crest_png.vtex_c", mod = "modifier_item_solar_crest_armor_addition" },
		{ id = "ash_shield", menu = "Ash Legion Shield", item = "item_ash_legion_shield", target = "none", kind = "all", neutral = true, icon = "panorama/images/items/ash_legion_shield_png.vtex_c", mod = "modifier_item_ash_legion_shield" },
	},
	PRE_ENABLE_ILLS = {
		{ id = "manta", menu = "Manta Style", ability = "item_manta", is_item = true, icon = "panorama/images/items/manta_png.vtex_c" },
		{ id = "bottle_illu", menu = "Bottle (Illusion)", ability = "item_bottle", is_item = true, is_bottle = true, icon = "panorama/images/items/bottle_illusion_png.vtex_c" },
		{ id = "phantasm", menu = "Chaos Knight: Phantasm", ability = "chaos_knight_phantasm", icon = "panorama/images/spellicons/chaos_knight_phantasm_png.vtex_c" },
		{ id = "conjure_image", menu = "Terrorblade: Conjure Image", ability = "terrorblade_conjure_image", icon = "panorama/images/spellicons/terrorblade_conjure_image_png.vtex_c" },
		{ id = "mirror_image", menu = "Naga Siren: Mirror Image", ability = "naga_siren_mirror_image", icon = "panorama/images/spellicons/naga_siren_mirror_image_png.vtex_c" },
		{ id = "doppelganger", menu = "Phantom Lancer: Doppelganger", ability = "phantom_lancer_doppelwalk", icon = "panorama/images/spellicons/phantom_lancer_doppelwalk_png.vtex_c" },
		{ id = "disruption", menu = "Shadow Demon: Disruption", ability = "shadow_demon_disruption", icon = "panorama/images/spellicons/shadow_demon_disruption_png.vtex_c" },
	},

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

	-- Disabling / Culling abilities that warrant a Pre-Stun reset BEFORE landing
	STUN_THREATS = {
		sven_storm_bolt = true, skeleton_king_hellfire_blast = true, chaos_knight_chaos_bolt = true,
		vengefulspirit_magic_missile = true, tiny_avalanche = true, earthshaker_fissure = true,
		nyx_assassin_impale = true, slardar_slithereen_crush = true, centaur_hoof_stomp = true,
		axe_culling_blade = true, lina_light_strike_array = true,
		lion_impale = true, alchemist_unstable_concoction = true, ogre_magi_fireblast = true,
		rubick_telekinesis = true, primal_beast_rock_throw = true, tusk_walrus_punch = true,
		sandking_burrowstrike = true, sven_warcry = false, windrunner_shackleshot = true,
		morphling_adaptive_strike_str = true, hoodwink_bushwhack = true,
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
	tab:Image(K.ICON_ARMLET)

	-- 1. Main Settings
	local p_main = tab:Create("Main Settings")
	local g_core = p_main:Create("arp_grp_core", Enum.GroupSide.Left)
	local g_thr = p_main:Create("arp_grp_thresh", Enum.GroupSide.Left)
	local g_combat = p_main:Create("arp_grp_combat", Enum.GroupSide.Right)
	local g_upd = p_main:Create("arp_grp_updates", Enum.GroupSide.Right)

	ui.enable = g_core:Switch("arp_enable", true, K.ICON_ARMLET)
	ui.enable:ToolTip("arp_enable_tip")

	ui.pipeline = g_core:Switch("arp_pipeline", true, "\u{f0e7}")
	ui.pipeline:ToolTip("arp_pipeline_tip")

	ui.dot_sync = g_core:Switch("arp_dot_sync", true, "\u{f714}")
	ui.dot_sync:ToolTip("arp_dot_sync_tip")

	ui.proj_sync = g_core:Switch("arp_proj_sync", true, "\u{f05b}")
	ui.proj_sync:ToolTip("arp_proj_sync_tip")

	ui.melee_sync = g_core:Switch("arp_melee_sync", true, "\u{f6de}")
	ui.melee_sync:ToolTip("arp_melee_sync_tip")

	local heal_list = {}
	for i = 1, #K.HEAL_ITEMS do
		local it = K.HEAL_ITEMS[i]
		heal_list[#heal_list + 1] = { it.menu, it.icon, true }
	end
	ui.abuse_heals = g_core:MultiSelect("arp_abuse_heals", heal_list, true)
	ui.abuse_heals:Icon("\u{f004}")
	ui.abuse_heals:ToolTip("arp_abuse_heals_tip")
	ui.abuse_heals:DragAllowed(true)

	local shield_list = {}
	for i = 1, #K.SHIELD_ITEMS do
		local it = K.SHIELD_ITEMS[i]
		shield_list[#shield_list + 1] = { it.menu, it.icon, true }
	end
	ui.abuse_shields = g_core:MultiSelect("arp_abuse_shields", shield_list, true)
	ui.abuse_shields:Icon("\u{f3ed}")
	ui.abuse_shields:ToolTip("arp_abuse_shields_tip")
	ui.abuse_shields:DragAllowed(true)

	local pre_list = {}
	for i = 1, #K.PRE_ENABLE_ILLS do
		local it = K.PRE_ENABLE_ILLS[i]
		pre_list[#pre_list + 1] = { it.menu, it.icon, true }
	end
	ui.enable_before_use = g_core:MultiSelect("arp_enable_before_use", pre_list, true)
	ui.enable_before_use:Icon("\u{f0e7}")
	ui.enable_before_use:ToolTip("arp_enable_before_use_tip")

	ui.cancel_attack_bm = g_core:Switch("arp_cancel_attack_bm", true, "panorama/images/items/blade_mail_png.vtex_c")
	ui.cancel_attack_bm:ToolTip("arp_cancel_attack_bm_tip")

	-- Threshold group: strictly 2 main controls (HP Threshold capped at 500 HP + pure Automatic Calculation)
	ui.hp_thr = g_thr:Slider("arp_hp_thr", 100, 500, 280, "%d HP")
	ui.hp_thr:Icon("\u{f004}")
	ui.hp_thr:ToolTip("arp_hp_thr_tip")

	ui.auto_thr = g_thr:Switch("arp_auto_thr", true, "\u{f201}")
	ui.auto_thr:ToolTip("arp_auto_thr_tip")

	ui.auto_on_atk = g_combat:Switch("arp_auto_on_atk", true, "\u{f6de}")
	ui.auto_on_atk:ToolTip("arp_auto_on_atk_tip")

	ui.auto_on_obj = g_combat:Switch("arp_auto_on_obj", true, "\u{f6d5}")
	ui.auto_on_obj:ToolTip("arp_auto_on_obj_tip")

	ui.auto_off_safe = g_combat:Switch("arp_auto_off_safe", false, "\u{f011}")
	ui.auto_off_safe:ToolTip("arp_auto_off_safe_tip")

	ui.auto_off_delay = g_combat:Slider("arp_auto_off_delay", 1, 8, 3, "%d s")
	ui.auto_off_delay:Icon("\u{f017}")
	ui.auto_off_delay:ToolTip("arp_auto_off_delay_tip")

	ui.auto_off_hp = g_combat:Slider("arp_auto_off_hp", 20, 100, 85, "%d%%")
	ui.auto_off_hp:Icon("\u{f004}")
	ui.auto_off_hp:ToolTip("arp_auto_off_hp_tip")

	ui.upd_mode = g_upd:Combo("arp_upd_mode", { "arp_upd_m_ask", "arp_upd_m_auto", "arp_upd_m_off" }, 0)
	ui.upd_mode:Icon("\u{f021}")
	ui.upd_mode:ToolTip("arp_upd_mode_tip")
	ui.upd_status = g_upd:Label("arp_upd_status_lbl", "\u{f05a}")
	ui.upd_check = g_upd:Button("arp_upd_check", function() end)
	ui.upd_check:Icon("\u{f019}")
	ui.upd_check:ToolTip("arp_upd_check_tip")
	ui.upd_changelog = g_upd:Button("arp_upd_changelog", function() end)
	ui.upd_changelog:Icon("\u{f15c}")
	ui.upd_changelog:ToolTip("arp_upd_changelog_tip")
	ui.upd_reload = g_upd:Button("arp_upd_reload", function() end)
	ui.upd_reload:Icon("\u{f2f1}")
	ui.upd_reload:ToolTip("arp_upd_reload_tip")
	ui.upd_reload:Visible(false)

	-- 2. Panel Settings
	local p_panels = tab:Create("Panel Settings")
	local g_hud = p_panels:Create("arp_grp_hud", Enum.GroupSide.Left)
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

	-- 3. Additional Settings
	local p_extra = tab:Create("Additional Settings")
	local g_safe = p_extra:Create("arp_grp_safety", Enum.GroupSide.Left)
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

	local g_dbg = p_extra:Create("arp_grp_debug", Enum.GroupSide.Right)
	ui.debug = g_dbg:Switch("arp_debug", false, "\u{f188}")
	ui.debug:ToolTip("arp_debug_tip")
end

-- ============================================================================
-- Runtime State
-- ============================================================================
local state = {
	last_game_time = nil,
	last_scan_at = 0,
	last_order_at = 0,
	last_order_clk = 0,
	last_upd_clk = 0,
	meas_frame_dt = 0.016,
	last_heal_at = 0,
	last_shield_at = 0,
	last_treads_at = 0,
	last_stop_at = 0,
	last_enemy_near = false,
	last_safe_off = false,
	last_melee_dmg = 0,
	last_total_burst = 0,
	last_max_single = 0,
	last_hero_cnt = 0,
	want_atk_target = nil,
	want_atk_until = 0,
	pending_recast = nil,

	-- Toggle FSM: nil | "need_re_on" | "watchdog_on" | "auto_on_wait"
	is_sabatons = false,
	was_armlet_on = false,
	armlet_bonus_hp = 550,
	toggle_fsm = nil,
	toggle_attempt = 0,
	re_on_sent_attempt = 0,
	watchdog_retried_attempt = 0,
	watchdog_retries = 0,
	saw_off_ack = false,
	recover_until_clk = 0,
	auto_off_at = 0,
	auto_off_clk = 0,
	last_fast_clk = 0,
	dbg_gate_at = {},
	toggle_off_at = 0,
	toggle_on_at = 0,
	toggle_off_clk = 0,
	toggle_on_clk = 0,
	re_on_due_at = 0,
	re_on_due_clk = 0,
	watchdog_until = 0,
	watchdog_until_clk = 0,
	ramp_until = 0,
	last_toggle_flash_at = 0,
	last_toggle_reason = "",

	-- Combat / Auto-OFF tracking
	was_alive = true,
	last_combat_at = 0,
	last_hp = nil,
	last_hp_time = 0,

	-- DoT tick tracker (per-modifier phase + live DPS from HP drops!)
	dot_active = false,
	dot_fastest_iv = 1.0,
	dot_count = 0,
	dot_timers = {},
	last_dot_tick_at = 0,
	dot_measured_iv = 1.0,
	last_dot_tick_dmg = 0,
	dot_dps = 0,
	heal_mult = 1.0,
	last_damage_at = 0,

	-- Incoming projectile, cast & melee swing/rhythm threat pools
	projs = {},
	linear_projs = {},
	cast_threats = {},
	enemy_swings = {},
	enemy_rhythm = {},
	enemy_close = {},
	last_hit_at = 0,
	last_hit_dmg = 0,
	obs_hit_a = 0,
	obs_hit_b = 0,
	obs_hit_at = -99,
	last_in_danger = false,
	last_any_proj = false,
	has_bash_threat = false,
	has_axe_helix = false,

	-- Dynamic threshold & HUD telemetry
	dyn_thr = 220,
	protect_thr = 320,
	max_close_hit = 0,
	ready_sustain = 0,
	hold_res = {},
	peak_thr = 220,
	peak_protect = 320,
	peak_thr_at = 0,
	peak_protect_at = 0,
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

	-- Updater state (identical to Puck Pro / Invoker Pro)
	upd = {
		st = "idle",
		latest = nil,
		head_sha = nil,
		remote_notes = nil,
		remote_history = nil,
		err = nil,
		req_id = 0,
		http_seq = 0,
		first = true,
		start_clock = os.clock(),
		next_tick = 0,
		last_tick = 0,
		busy_since = 0,
		checked_latest = false,
		pending_reload = false,
		force_reload = false,
		reload_at = nil,
		dup_reload_at = nil,
		dup_warn = nil,
		post_checked = false,
		auto_shown = nil,
		notified = nil,
		last_lang = nil,
		last_mode = nil,
		card_open = false,
		card_mode = "whatsnew",
		card_opened_at = 0,
		card_rect = nil,
		btns = {},
		mouse_down = false,
		scroll = 0,
		max_scroll = 0,
		sb_rect = nil,
		sb_drag = nil,
		layout_cache = nil,
	},
}

local H = {}
local R = {
	fonts_loaded = false,
	f_bold = nil,
	f_reg = nil,
	f_small = nil,
	font_n = nil,
	font_b = nil,
	font_panel = nil,
	font_icon = nil,
	theme = nil,
	theme_at = 0,
	armlet_img = nil,
	text_sz = {},
	text_sz_n = 0,
}

-- ============================================================================
-- Core Helpers & Math
-- ============================================================================
function H.now()
	return (GameRules and GameRules.GetGameTime and GameRules.GetGameTime()) or os.clock()
end

function H.ping_out()
	if NetChannel and type(NetChannel.GetAvgLatency) == "function" then
		local ok, p = pcall(NetChannel.GetAvgLatency, Enum.Flow.FLOW_OUTGOING)
		if ok and type(p) == "number" and p >= 0 and p < 1.5 then
			return math.max(0.005, p)
		end
	end
	return 0.04
end

function H.ping_in()
	if NetChannel and type(NetChannel.GetAvgLatency) == "function" then
		local ok, p = pcall(NetChannel.GetAvgLatency, Enum.Flow.FLOW_INCOMING)
		if ok and type(p) == "number" and p >= 0 and p < 1.5 then
			return math.max(0.005, p)
		end
	end
	return H.ping_out()
end

function H.rtt()
	return math.max(0.015, H.ping_out() + H.ping_in())
end

function H.ping()
	return H.rtt() * 0.5
end

function H.frame_dt()
	local g_dt = (GlobalVars and GlobalVars.GetAbsFrameTime and GlobalVars.GetAbsFrameTime()) or 0.016
	return H.clamp(math.max(state.meas_frame_dt or 0.016, g_dt), 0.004, 0.15)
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

function H.dbg_gate(key, msg)
	if not (ui.debug and ui.debug:Get()) then return end
	local clk = os.clock()
	if (clk - (state.dbg_gate_at[key] or 0)) < 0.25 then return end
	state.dbg_gate_at[key] = clk
	Log.Write("[ArmletPro:" .. tostring(key) .. "] " .. tostring(msg))
end

-- Register UI callbacks AFTER state & H.clamp exist so SetCallback(..., true) never sees nil!
do
	local function refresh_disabled()
		local on = ui.enable:Get()
		local auto_off = on and ui.auto_off_safe:Get()
		local hud_on = on and ui.hud_enable:Get()
		ui.pipeline:Disabled(not on)
		ui.dot_sync:Disabled(not on)
		ui.proj_sync:Disabled(not on)
		ui.melee_sync:Disabled(not on)
		ui.abuse_heals:Disabled(not on)
		ui.abuse_shields:Disabled(not on)
		ui.enable_before_use:Disabled(not on)
		ui.cancel_attack_bm:Disabled(not on)
		ui.hp_thr:Disabled(not on)
		ui.auto_thr:Disabled(not on)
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
	ui.enable:SetCallback(refresh_disabled, true)
	ui.auto_thr:SetCallback(function()
		state.peak_thr_at = 0
		state.peak_protect_at = 0
		state.last_scan_at = 0
		if not ui.auto_thr:Get() then
			local m = H.clamp(ui.hp_thr:Get() or 280, 100, 500)
			state.dyn_thr = m
			state.peak_thr = m
			state.protect_thr = m
			state.peak_protect = m
		end
		refresh_disabled()
	end, true)
	ui.hp_thr:SetCallback(function()
		if not ui.auto_thr:Get() then
			local m = H.clamp(ui.hp_thr:Get() or 280, 100, 500)
			state.dyn_thr = m
			state.peak_thr = m
			state.protect_thr = m
			state.peak_protect = m
			state.peak_thr_at = 0
			state.peak_protect_at = 0
		end
	end, true)
	ui.auto_off_safe:SetCallback(refresh_disabled, true)
	ui.hud_enable:SetCallback(refresh_disabled, true)
	ui.hud_compact:SetCallback(refresh_disabled, true)
	refresh_disabled()
end

function H.armor_mult(me)
	if NPC.GetArmorDamageMultiplier then
		local m = NPC.GetArmorDamageMultiplier(me)
		if m and m > 0 then return m end
	end
	local armor = (NPC.GetPhysicalArmorValue and NPC.GetPhysicalArmorValue(me, false)) or 0
	return 1.0 - (0.06 * armor) / (1.0 + 0.06 * math.abs(armor))
end

function H.magic_mult(me)
	if NPC.GetMagicalArmorDamageMultiplier then
		local m = NPC.GetMagicalArmorDamageMultiplier(me)
		if m and m > 0 then return H.clamp(m, 0.02, 2.5) end
	end
	local mr = (NPC.GetMagicalArmorValue and NPC.GetMagicalArmorValue(me)) or 0.25
	return H.clamp(1.0 - mr, 0.05, 2.0)
end

function H.unit_hit_damage(u, me, arm_m, mag_m, blk, s_amp, illu_mult)
	if not u or not me then return 0, 0, false end
	local raw_atk = (NPC.GetTrueMaximumDamage and NPC.GetTrueMaximumDamage(u)) or 68
	local disarmed = NPC.HasState and NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_DISARMED)
	if disarmed then return 0, 0, false end
	local is_hero = NPC.IsHero(u)
	local is_illu = NPC.IsIllusion(u)
	local i_m = illu_mult or 1.0
	local base_phys = math.max(0, raw_atk * arm_m - blk) * i_m
	if not is_hero or is_illu then
		return base_phys, base_phys, false
	end

	local amp = s_amp or H.spell_amp(u)
	local passives_off = NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_PASSIVES_DISABLED)
	local max_crit_mult = 1.0
	local extra_flat = 0
	local proc_magic, proc_phys, proc_pure, helix_pure = 0, 0, 0, 0
	local hit_mult = 1
	local has_bash = false

	for s = 0, 12 do
		local ab = NPC.GetAbilityByIndex(u, s)
		if ab and Ability.GetLevel(ab) > 0 then
			local an = Ability.GetName(ab)
			if an then
				local ck = K.CRIT_ABILITIES[an]
				if ck and not passives_off and Ability.GetCooldown(ab) <= 0.4 then
					local cm = (Ability.GetLevelSpecialValueFor(ab, ck) or 100) / 100.0
					if cm > max_crit_mult then max_crit_mult = cm end
				end
				if an == "lycan_shapeshift" then
					local since_u = Ability.SecondsSinceLastUse and Ability.SecondsSinceLastUse(ab) or -1
					local dur = Ability.GetLevelSpecialValueFor(ab, "duration") or 0
					if since_u >= 0 and since_u < dur then
						local cm = (Ability.GetLevelSpecialValueFor(ab, "crit_multiplier") or 100) / 100.0
						if cm > max_crit_mult then max_crit_mult = cm end
					end
				end
				local ank = K.ATTACK_NUKES[an]
				if ank and Ability.GetCooldown(ab) <= 0.4 then
					if ank.crit then
						local cm = (Ability.GetLevelSpecialValueFor(ab, ank.crit) or 100) / 100.0
						if cm > max_crit_mult then max_crit_mult = cm end
					end
					if ank.flat then
						local fl = Ability.GetLevelSpecialValueFor(ab, ank.flat) or 0
						if fl > extra_flat then extra_flat = fl end
					end
				end
				if an == "obsidian_destroyer_arcane_orb" and Ability.GetToggleState and Ability.GetToggleState(ab) then
					proc_pure = proc_pure + ((NPC.GetMana(u) or 600) * 0.14)
				elseif an == "silencer_glaives_of_wisdom" and Ability.GetToggleState and Ability.GetToggleState(ab) then
					proc_pure = proc_pure + ((Hero.GetIntellectTotal and Hero.GetIntellectTotal(u) or 60) * 0.65)
				elseif an == "kunkka_tidebringer" and Ability.IsReady(ab) then
					extra_flat = extra_flat + (Ability.GetLevelSpecialValueFor(ab, "damage_bonus") or 120)
				elseif (an == "weaver_geminate_attack" or an == "legion_commander_moment_of_courage") and Ability.GetCooldown(ab) <= 0.4 then
					hit_mult = 2
				elseif an == "axe_counter_helix" and not passives_off and Ability.GetCooldown(ab) <= 0.4 then
					local hd = Ability.GetLevelSpecialValueFor(ab, "damage") or 165
					helix_pure = helix_pure + hd * 0.75
				elseif not passives_off and (an == "slardar_bash" or an == "spirit_breaker_greater_bash" or an == "faceless_void_time_lock" or an == "troll_warlord_berserkers_rage") then
					has_bash = true
				end
			end
		end
	end
	for c_item, c_key in pairs(K.CRIT_ITEMS) do
		local cit = NPC.GetItem(u, c_item, true)
		if cit then
			local cm = (Ability.GetSpecialValueFor and Ability.GetSpecialValueFor(cit, c_key) or 175) / 100.0
			if cm > max_crit_mult then max_crit_mult = cm end
		end
	end
	local echo = NPC.GetItem(u, "item_echo_sabre", true) or NPC.GetItem(u, "item_harpoon", true)
	if echo and (not NPC.IsRanged(u)) and Ability.GetCooldown(echo) <= 0.4 then
		hit_mult = 2
	end
	if NPC.GetItem(u, "item_basher", true) or NPC.GetItem(u, "item_abyssal_blade", true) then
		has_bash = true
		proc_phys = proc_phys + 65
	end
	if NPC.HasModifier(u, "modifier_item_silver_edge_windwalk") then
		proc_phys = proc_phys + 160
	elseif NPC.HasModifier(u, "modifier_item_invisibility_edge_windwalk") then
		proc_phys = proc_phys + 150
	end
	if NPC.GetItem(u, "item_monkey_king_bar", true) then proc_magic = proc_magic + 70 end
	if NPC.GetItem(u, "item_maelstrom", true) then proc_magic = proc_magic + 60 end
	if NPC.GetItem(u, "item_mjollnir", true) then proc_magic = proc_magic + 85 end
	if NPC.GetItem(u, "item_bloodthorn", true) then proc_magic = proc_magic + 55 end
	if NPC.GetItem(u, "item_revenants_brooch", true) then proc_magic = proc_magic + (raw_atk * 0.55) end
	if NPC.GetItem(u, "item_witch_blade", true) or NPC.GetItem(u, "item_devastator", true) then
		local u_int = (Hero.GetIntellectTotal and Hero.GetIntellectTotal(u)) or 50
		proc_magic = proc_magic + u_int * 0.75
	end
	if NPC.GetItem(u, "item_diffusal_blade", true) or NPC.GetItem(u, "item_disperser", true) then
		proc_phys = proc_phys + 40
	end
	local sw_mod = NPC.GetModifier and NPC.GetModifier(me, "modifier_ursa_fury_swipes_damage_increase")
	if sw_mod and Modifier.GetStackCount then
		proc_phys = proc_phys + (Modifier.GetStackCount(sw_mod) or 0) * 28
	end
	local phys_total = math.max(0, (raw_atk * max_crit_mult + extra_flat + proc_phys) * arm_m - blk)
	local clean_hit = phys_total + (proc_magic * (1.0 + amp) * mag_m) + proc_pure
	local single_hit = clean_hit + helix_pure
	return single_hit, single_hit * hit_mult, has_bash, clean_hit
end

function H.eval_enemy_items(u, me, d, move_spd, s_amp, arm_m, mag_m)
	local best_it1, best_it2 = 0, 0
	local instant_it = 0
	local aura_dps = 0
	local has_disable = false
	local has_vessel = false
	local eblade_amp = 1.0
	local muted = NPC.HasState and NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_MUTED)
	local mana = (NPC.GetMana and NPC.GetMana(u)) or 9999

	local function push_it(v, is_instant)
		if v > best_it1 then
			best_it2 = best_it1
			best_it1 = v
		elseif v > best_it2 then
			best_it2 = v
		end
		if is_instant and v > instant_it then
			instant_it = v
		end
	end

	-- Aura / active-buff items around enemy (apply even if muted or already active)
	if d <= 750 and NPC.GetItem(u, "item_radiance", true) then
		aura_dps = aura_dps + 60 * mag_m * (1.0 + s_amp)
	end
	if NPC.HasModifier and NPC.HasModifier(u, "modifier_item_mjollnir_static") and d <= 900 then
		push_it(180 * (1.0 + s_amp) * mag_m, false)
	end

	if not muted then
		local approach = move_spd * 0.35 + 120
		local function item_ready(name, max_rng)
			local it = NPC.GetItem(u, name, true)
			if not it or not Ability.IsReady(it) then return nil, false end
			if (Ability.GetManaCost(it) or 0) > mana then return nil, false end
			local cr = (Ability.GetCastRange and Ability.GetCastRange(it)) or max_rng
			if cr <= 0 then cr = max_rng end
			if d > (cr + approach) then return nil, false end
			return it, d <= (cr + 90)
		end

		for dg = 1, #K.DAGONS do
			local dab, in_cast = item_ready(K.DAGONS[dg], 800)
			if dab then
				local d_raw = Ability.GetSpecialValueFor and Ability.GetSpecialValueFor(dab, "damage") or (300 + dg * 100)
				push_it(d_raw * (1.0 + s_amp) * mag_m, in_cast)
			end
		end

		local eb, eb_in_cast = item_ready("item_ethereal_blade", 800)
		if eb then
			local attr_v = 75
			if Hero and Hero.GetPrimaryAttribute and Enum and Enum.Attributes then
				local pa = Hero.GetPrimaryAttribute(me)
				if pa == Enum.Attributes.DOTA_ATTRIBUTE_STRENGTH then
					attr_v = (Hero.GetStrengthTotal and Hero.GetStrengthTotal(me)) or 75
				elseif pa == Enum.Attributes.DOTA_ATTRIBUTE_AGILITY then
					attr_v = (Hero.GetAgilityTotal and Hero.GetAgilityTotal(me)) or 75
				elseif pa == Enum.Attributes.DOTA_ATTRIBUTE_INTELLECT then
					attr_v = (Hero.GetIntellectTotal and Hero.GetIntellectTotal(me)) or 75
				else
					attr_v = (((Hero.GetStrengthTotal and Hero.GetStrengthTotal(me)) or 50)
						+ ((Hero.GetAgilityTotal and Hero.GetAgilityTotal(me)) or 50)
						+ ((Hero.GetIntellectTotal and Hero.GetIntellectTotal(me)) or 50)) * 0.45
				end
			end
			eblade_amp = 1.40
			push_it((50 + attr_v * 1.5) * (1.0 + s_amp) * mag_m * 1.25, eb_in_cast)
		end

		local sh, sh_in_cast = item_ready("item_shivas_guard", 750)
		if sh then
			push_it(200 * (1.0 + s_amp) * mag_m, sh_in_cast)
		end
		if item_ready("item_overwhelming_blink", 1200) then
			local st = (Hero.GetStrengthTotal and Hero.GetStrengthTotal(u)) or 80
			push_it((100 + st * 0.5) * (1.0 + s_amp) * mag_m)
		end
		if item_ready("item_angels_demise", 900) then
			push_it(250 * (1.0 + s_amp) * mag_m)
		elseif item_ready("item_phylactery", 900) then
			push_it(150 * (1.0 + s_amp) * mag_m)
		end
		if item_ready("item_bloodthorn", 900) then
			push_it(240 * (1.0 + s_amp) * mag_m)
		elseif item_ready("item_orchid", 900) then
			push_it(150 * (1.0 + s_amp) * mag_m)
		end
		if item_ready("item_spirit_vessel", 950) then
			aura_dps = aura_dps + (55 * (1.0 + s_amp) * mag_m)
			push_it(160 * (1.0 + s_amp) * mag_m)
			has_vessel = true
		elseif item_ready("item_urn_of_shadows", 950) then
			aura_dps = aura_dps + (30 * (1.0 + s_amp) * mag_m)
			push_it(90 * (1.0 + s_amp) * mag_m)
		end
		if item_ready("item_abyssal_blade", 200) then
			has_disable = true
			push_it(120 * arm_m)
		end
		if item_ready("item_sheepstick", 800) then
			has_disable = true
		end
	end

	return best_it1, best_it2, has_disable, aura_dps, eblade_amp, has_vessel, instant_it
end

function H.mitigate(me, raw, kind)
	if not raw or raw <= 0 then return 0 end
	if kind == "pure" then return raw end
	if kind == "magic" then return raw * H.magic_mult(me) end
	return raw * H.armor_mult(me)
end

function H.spell_amp(unit)
	if not unit then return 0 end
	local base = (NPC.GetBaseSpellAmp and NPC.GetBaseSpellAmp(unit)) or 0
	local mod_amp = 0
	if NPC.GetModifierProperty and Enum and Enum.ModifierFunction and Enum.ModifierFunction.MODIFIER_PROPERTY_SPELL_AMPLIFY_PERCENTAGE then
		mod_amp = mod_amp + (NPC.GetModifierProperty(unit, Enum.ModifierFunction.MODIFIER_PROPERTY_SPELL_AMPLIFY_PERCENTAGE) or 0)
	end
	if NPC.GetModifierPropertyHighest and Enum and Enum.ModifierFunction and Enum.ModifierFunction.MODIFIER_PROPERTY_SPELL_AMPLIFY_PERCENTAGE_UNIQUE then
		mod_amp = mod_amp + (NPC.GetModifierPropertyHighest(unit, Enum.ModifierFunction.MODIFIER_PROPERTY_SPELL_AMPLIFY_PERCENTAGE_UNIQUE) or 0)
	end
	local pct = (mod_amp ~= 0) and mod_amp or base
	if pct > 1.0 then pct = pct / 100.0 end
	return H.clamp(pct, 0, 2.5)
end

function H.get_damage_block(me)
	if not me then return 0 end
	if NPC.HasModifier(me, "modifier_item_crimson_guard_extra") then return 75 end
	local cg = NPC.GetItem(me, "item_crimson_guard", true)
	if cg then return 42 end
	local vg = NPC.GetItem(me, "item_vanguard", true)
	if vg then return 35 end
	return 0
end

function H.get_shield_absorb(me)
	if not me then return 0 end
	local absorb = 0
	if NPC.HasModifier(me, "modifier_item_pipe_barrier") then absorb = absorb + 350 end
	if NPC.HasModifier(me, "modifier_item_glimmer_cape_fade") then absorb = absorb + 250 end
	if NPC.HasModifier(me, "modifier_item_pavise_shield") then absorb = absorb + 250 end
	if NPC.HasModifier(me, "modifier_item_crimson_guard_extra") then absorb = absorb + 140 end
	if NPC.HasModifier(me, "modifier_item_ash_legion_shield") then absorb = absorb + 250 end
	if NPC.HasModifier(me, "modifier_abaddon_aphotic_shield") then absorb = absorb + 200 end
	return absorb
end

function H.get_heal_mult(me)
	if not me then return 1.0 end
	if state.ice_blast_active then return 0.0 end
	local mult = 1.0
	if NPC.HasModifier then
		if NPC.HasModifier(me, "modifier_item_spirit_vessel_damage") then mult = mult * 0.55 end
		if NPC.HasModifier(me, "modifier_item_skadi_slow") then mult = mult * 0.60 end
		if NPC.HasModifier(me, "modifier_item_shivas_guard_aura") then mult = mult * 0.75 end
		if NPC.HasModifier(me, "modifier_venomancer_noxious_plague_primary") then mult = mult * 0.70 end
		if NPC.HasModifier(me, "modifier_drow_ranger_frost_arrows_hypothermia") then mult = mult * 0.75 end
	end
	if NPC.GetModifierProperty and Enum and Enum.ModifierFunction then
		local fn = Enum.ModifierFunction.MODIFIER_PROPERTY_HEAL_AMPLIFY_PERCENTAGE_TARGET
			or Enum.ModifierFunction.MODIFIER_PROPERTY_HP_REGEN_AMPLIFY_PERCENTAGE
		if fn then
			local amp = NPC.GetModifierProperty(me, fn) or 0
			if amp < 0 and amp >= -95 then
				mult = math.min(mult, math.max(0.05, 1.0 + amp / 100.0))
			end
		end
	end
	return H.clamp(mult, 0.0, 1.5)
end

function H.get_ready_sustain_pool(me, active_absorb)
	local pool = active_absorb or 0
	if not me then return pool end
	local mana = NPC.GetMana(me) or 0
	local hm = state.heal_mult or H.get_heal_mult(me)

	if ui.abuse_shields then
		local s_vals = {
			["Glimmer Cape"] = { item = "item_glimmer_cape", v = 260 },
			["Pipe of Insight"] = { item = "item_pipe", v = 350 },
			["Crimson Guard"] = { item = "item_crimson_guard", v = 220 },
			["Pavise"] = { item = "item_pavise", v = 240 },
			["Solar Crest"] = { item = "item_solar_crest", v = 280 },
			["Ash Legion Shield"] = { item = "item_ash_legion_shield", v = 240, neutral = true },
		}
		local en_s = ui.abuse_shields:ListEnabled() or {}
		for i = 1, #en_s do
			local sp = s_vals[en_s[i]]
			if sp then
				local it = H.get_item_any(me, sp.item, sp.neutral)
				if it and Ability.IsReady(it) and (Ability.GetManaCost(it) or 0) <= mana then
					pool = pool + sp.v
				end
			end
		end
	end

	if ui.abuse_heals and (not state.ice_blast_active) and hm > 0.05 then
		local h_vals = {
			["Guardian Greaves"] = { item = "item_guardian_greaves", v = 320 },
			["Mekansm"] = { item = "item_mekansm", v = 250 },
			["Holy Locket"] = { item = "item_holy_locket", charges = 15 },
			["Magic Stick"] = { item = "item_magic_stick", charges = 15 },
			["Magic Wand"] = { item = "item_magic_wand", charges = 15 },
			["Faerie Fire"] = { item = "item_faerie_fire", v = 85 },
			["Healing Lotus"] = { item = "item_famango", v = 125 },
			["Great Healing Lotus"] = { item = "item_great_famango", v = 360 },
			["Greater Healing Lotus"] = { item = "item_greater_famango", v = 650 },
			["Cheese"] = { item = "item_cheese", v = 900 },
		}
		local en_h = ui.abuse_heals:ListEnabled() or {}
		for i = 1, #en_h do
			local hp_sp = h_vals[en_h[i]]
			if hp_sp then
				local it = H.get_item_any(me, hp_sp.item, false)
				if it and Ability.IsReady(it) and (Ability.GetManaCost(it) or 0) <= mana then
					if hp_sp.charges then
						local ch = (Item.GetCurrentCharges and Item.GetCurrentCharges(it)) or 0
						if ch > 0 then pool = pool + math.min(350, ch * hp_sp.charges) * hm end
					else
						pool = pool + (hp_sp.v or 150) * hm
					end
				end
			end
		end
	end
	return pool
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
	local sab = NPC.GetItem(me, K.ITEM_SABATONS, true)
	if sab and (not Item.IsItemEnabled or Item.IsItemEnabled(sab)) then
		state.is_sabatons = true
		local str_b = (Ability.GetSpecialValueFor and Ability.GetSpecialValueFor(sab, "toggle_bonus_strength"))
			or (Ability.GetSpecialValueFor and Ability.GetSpecialValueFor(sab, "bonus_strength_active"))
			or 30
		state.armlet_bonus_hp = (str_b > 0 and str_b < 80) and (str_b * 22) or 660
		return sab
	end
	local it = NPC.GetItem(me, K.ITEM_NAME, true)
	if it and (not Item.IsItemEnabled or Item.IsItemEnabled(it)) then
		state.is_sabatons = false
		local str_b = (Ability.GetSpecialValueFor and Ability.GetSpecialValueFor(it, "toggle_bonus_strength")) or 25
		state.armlet_bonus_hp = (str_b > 0 and str_b < 80) and (str_b * 22) or 550
		return it
	end
	state.is_sabatons = false
	state.armlet_bonus_hp = 550
	return nil
end

function H.has_armlet_mod(me)
	if not me then return false end
	for mod_name in pairs(K.MOD_ARMLET_SET) do
		if NPC.HasModifier(me, mod_name) then
			return true
		end
	end
	return false
end

function H.is_armlet_on(me, armlet)
	if not me or not armlet then return false end
	if H.has_armlet_mod(me) then return true end
	if Ability and type(Ability.GetToggleState) == "function" then
		return Ability.GetToggleState(armlet) == true
	end
	return false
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

function H.can_auto_on_now(me, armlet, clk)
	if not me or not armlet or state.toggle_fsm ~= nil then return false end
	if H.has_armlet_mod(me) or H.is_armlet_on(me, armlet) then return false end
	local rtt = H.rtt()
	if (clk - (state.toggle_on_clk or 0)) < math.max(0.38, rtt + 0.22) then return false end
	if (clk - (state.last_order_clk or 0)) < math.max(0.20, rtt * 0.5 + 0.14) then return false end
	if (clk - (state.auto_off_clk or 0)) < 0.45 then return false end
	if clk < (state.recover_until_clk or 0) then return false end
	if (Ability.GetCooldown(armlet) or 0) > 0.005 then return false end
	return H.can_toggle_now(me, armlet)
end

function H.send_armlet_toggle(me, armlet)
	if not me or not armlet then return false end
	local pl = Players.GetLocal()
	if pl then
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
	if Ability and type(Ability.Toggle) == "function" then
		Ability.Toggle(armlet, false, false, true, K.ORDER_ID)
		return true
	end
	return false
end

function H.issue_stop_attack(me, now)
	if not me then return false end
	if now and (now - state.last_stop_at) < 0.08 then return false end
	local pl = Players.GetLocal()
	if not pl then return false end
	Player.PrepareUnitOrders(
		pl,
		Enum.UnitOrder.DOTA_UNIT_ORDER_STOP,
		nil,
		Vector(0, 0, 0),
		nil,
		Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY,
		me,
		false,
		false,
		false,
		true,
		K.ORDER_ID,
		false
	)
	if now then state.last_stop_at = now end
	return true
end

function H.get_item_any(me, item_name, allow_neutral)
	if not me or not item_name then return nil end
	local it = NPC.GetItem(me, item_name, true)
	if not it and allow_neutral and NPC.GetItemByIndex then
		local ns = NPC.GetItemByIndex(me, 16)
		if ns and Ability.GetName(ns) == item_name then
			it = ns
		end
	end
	if not it then return nil end
	if Item.IsItemEnabled and not Item.IsItemEnabled(it) then return nil end
	return it
end

function H.is_bottle_illusion(ab)
	if not ab then return false end
	if Bottle and type(Bottle.GetRuneType) == "function" then
		local ok, rt = pcall(Bottle.GetRuneType, ab)
		if ok and rt then
			local illu_enum = Enum and Enum.RuneType and Enum.RuneType.DOTA_RUNE_ILLUSION or 2
			if rt == illu_enum or rt == 2 then return true end
		end
	end
	if Property and type(Property.GetInt) == "function" then
		local ok, rt = pcall(Property.GetInt, ab, "m_iStoredRuneType")
		if ok and rt == 2 then return true end
	end
	return false
end

function H.is_attack_target_eligible(me, target)
	if not me or not target or not Entity.IsEntity(target) or not Entity.IsAlive(target) then
		return false
	end
	if Entity.IsSameTeam(me, target) then return false end
	if NPC.IsHero(target) or NPC.IsIllusion(target) then
		return ui.auto_on_atk:Get()
	end
	if ui.auto_on_obj:Get() then
		if NPC.IsTower(target) or NPC.IsBarracks(target) or (NPC.IsRoshan and NPC.IsRoshan(target)) then
			return true
		end
		local cn = Entity.GetClassName(target)
		if cn == "C_DOTA_BaseNPC_Fort" then
			return true
		end
	end
	return false
end

function H.find_blademail_target(me, max_range)
	if not me then return nil end
	local mp = Entity.GetAbsOrigin(me)
	if not mp then return nil end
	local near_h = Heroes.InRadius(mp, max_range, Entity.GetTeamNum(me), Enum.TeamType.TEAM_ENEMY)
	if not near_h then return nil end
	for i = 1, #near_h do
		local h = near_h[i]
		if h and Entity.IsAlive(h) and not Entity.IsDormant(h) then
			if NPC.HasModifier(h, "modifier_item_blade_mail_reflect")
				or NPC.HasModifier(h, "modifier_nyx_assassin_spiked_carapace") then
				if H.is_facing_pos(me, Entity.GetAbsOrigin(h), 0.35) then
					return h
				end
			end
		end
	end
	return nil
end

function H.cast_self_item(me, it, tgt_mode)
	if not me or not it then return false end
	if tgt_mode == "self" then
		if Ability and type(Ability.CastTarget) == "function" then
			Ability.CastTarget(it, me, false, false, true, K.ORDER_ID)
			return true
		end
	else
		if Ability and type(Ability.CastNoTarget) == "function" then
			Ability.CastNoTarget(it, false, false, true, K.ORDER_ID)
			return true
		end
	end
	return false
end

function H.try_abuse_shield(me, now, hp, thr, danger, threat_dmg, cd, force_emg)
	if not danger then return false end
	if (now - state.last_shield_at) < 0.22 then return false end
	if NPC.IsStunned(me) or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_MUTED)
		or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_HEXED)
		or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_OUT_OF_GAME) then
		return false
	end

	local on_cd = cd > 0.015 or now < state.ramp_until or os.clock() < (state.recover_until_clk or 0)
	local high_focus = state.last_hero_cnt >= 2 or state.last_total_burst >= 450
	local need_bridge = on_cd and hp <= math.max(thr + 160, 480) and (threat_dmg >= (hp * 0.20) or (hp - threat_dmg) <= 135 or hp <= math.max(340, thr * 0.82))
	local lethal_now = (hp - threat_dmg) <= math.max(105, state.axe_dunk_floor) and hp <= math.max(thr + 220, 800)
	local multi_burst = high_focus and hp <= math.max(thr, 540) and state.last_total_burst >= (hp * 0.65)
	if not (force_emg or need_bridge or lethal_now or multi_burst) then
		return false
	end

	local by_menu = {}
	for i = 1, #K.SHIELD_ITEMS do
		by_menu[K.SHIELD_ITEMS[i].menu] = K.SHIELD_ITEMS[i]
	end
	local enabled = ui.abuse_shields:ListEnabled() or {}
	local mana = NPC.GetMana(me) or 0
	for i = 1, #enabled do
		local info = by_menu[enabled[i]]
		if info then
			local it = H.get_item_any(me, info.item, info.neutral)
			if it and Ability.IsReady(it) and (Ability.GetManaCost(it) or 0) <= mana then
				if (not info.mod) or (not NPC.HasModifier(me, info.mod)) then
					if H.cast_self_item(me, it, info.target) then
						state.last_shield_at = now
						H.dbg("Abuse Shield: " .. info.menu .. " HP=" .. tostring(hp))
						return true
					end
				end
			end
		end
	end
	return false
end

function H.try_abuse_heal(me, now, hp, thr, danger, threat_dmg, cd, force_emg)
	if not danger or state.ice_blast_active or (state.heal_mult or 1.0) <= 0.05 then return false end
	if (now - state.last_heal_at) < 0.22 then return false end
	if NPC.IsStunned(me) or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_MUTED)
		or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_HEXED)
		or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_OUT_OF_GAME) then
		return false
	end

	local on_cd = cd > 0.015 or now < state.ramp_until or os.clock() < (state.recover_until_clk or 0)
	local lethal_floor = math.max(95, state.axe_dunk_floor)
	local dying_in_cd = on_cd and ((hp - threat_dmg) <= lethal_floor or hp <= math.max(250, math.min(thr * 0.70, 440)))
	local emergency = (hp - threat_dmg) <= lethal_floor and hp <= math.max(460, thr * 0.85)
	if not (force_emg or dying_in_cd or emergency) then
		return false
	end

	local by_menu = {}
	for i = 1, #K.HEAL_ITEMS do
		by_menu[K.HEAL_ITEMS[i].menu] = K.HEAL_ITEMS[i]
	end
	local enabled = ui.abuse_heals:ListEnabled() or {}
	local mana = NPC.GetMana(me) or 0
	for i = 1, #enabled do
		local info = by_menu[enabled[i]]
		if info then
			-- Keep Cheese strictly for true near-death emergency!
			local allow_item = (info.id ~= "cheese") or (hp <= 240 or (hp - threat_dmg) <= 45)
			if allow_item then
				local it = H.get_item_any(me, info.item, false)
				if it and Ability.IsReady(it) and (Ability.GetManaCost(it) or 0) <= mana then
					local charges = info.req_charges and ((Item.GetCurrentCharges and Item.GetCurrentCharges(it)) or 0) or 1
					if charges > 0 then
						if H.cast_self_item(me, it, info.target) then
							state.last_heal_at = now
							H.dbg("Abuse Heal: " .. info.menu .. " HP=" .. tostring(hp))
							return true
						end
					end
				end
			end
		end
	end
	return false
end

function H.try_treads_str_rescue(me, now, hp, danger)
	if not danger or state.is_sabatons then return false end
	if hp > 430 then return false end
	if (now - state.last_treads_at) < 0.16 then return false end
	if not PowerTreads or type(PowerTreads.GetStats) ~= "function" then return false end
	if not Enum or not Enum.Attributes or not Enum.Attributes.DOTA_ATTRIBUTE_STRENGTH then return false end
	local pt = H.get_item_any(me, "item_power_treads", false)
	if not pt or not Ability.IsReady(pt) then return false end
	local cur_stat = PowerTreads.GetStats(pt)
	if cur_stat ~= nil and cur_stat ~= Enum.Attributes.DOTA_ATTRIBUTE_STRENGTH then
		if H.cast_self_item(me, pt, "none") then
			state.last_treads_at = now
			H.dbg("Treads -> STR rescue! HP=" .. tostring(hp))
			return true
		end
	end
	return false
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
	local ext_recent = (os.clock() - (state.ext_toggle_blocked_at or -99)) <= 6.0
	if state.builtin_widget and type(state.builtin_widget.Get) == "function" then
		local ok, val = pcall(state.builtin_widget.Get, state.builtin_widget)
		state.builtin_conflict = (ok and val == true) or ext_recent
	else
		state.builtin_conflict = ext_recent
	end
end

-- ============================================================================
-- Threat, DoT, Projectile & Dynamic Threshold Engine
-- ============================================================================
function H.update_dots_and_hp(me, now, is_on)
	local hp = Entity.GetHealth(me) or 0
	local armlet_just_off = (state.was_armlet_on and not is_on)
		or ((now - (state.toggle_off_at or -99)) <= 0.25)
		or ((now - (state.auto_off_at or -99)) <= 0.45)
	local in_fsm = state.toggle_fsm ~= nil
	state.was_armlet_on = is_on == true
	if state.last_hp ~= nil then
		local delta = state.last_hp - hp
		-- Ignore our own Armlet/Sabatons OFF (-550 / -660 HP) & Auto-OFF drops so POST_HIT / last_damage_at never false-triggers!
		if delta >= 4 and (not in_fsm) and not (armlet_just_off and delta >= 180) then
			if state.dot_active and delta <= 125 then
				local gap = now - state.last_dot_tick_at
				state.last_dot_tick_dmg = delta
				if gap >= 0.08 and gap <= 3.2 then
					state.dot_measured_iv = state.dot_measured_iv * 0.55 + gap * 0.45
					local inst_dps = H.clamp(delta / gap, 0, 550)
					state.dot_dps = state.dot_dps * 0.50 + inst_dps * 0.50
				end
				state.last_dot_tick_at = now
			end
			local is_huskar_spear_self = (NPC.GetUnitName(me) == "npc_dota_hero_huskar")
				and delta <= math.max(36, (state.last_hp or hp) * 0.065)
				and (NPC.IsAttacking(me) or (now <= (state.want_atk_until or -99) + 0.10))
			if delta >= 12 and (not armlet_just_off) and (not is_huskar_spear_self) then
				state.last_hit_at = now
				state.last_hit_dmg = delta
				if delta >= 25 then
					local obs_cap = math.min(delta, 460)
					if (now - (state.obs_hit_at or -99)) > 3.5 then
						state.obs_hit_a = obs_cap
						state.obs_hit_b = 0
					else
						state.obs_hit_b = state.obs_hit_a or 0
						state.obs_hit_a = obs_cap
					end
					state.obs_hit_at = now
				end
				for k, sw in pairs(state.enemy_swings) do
					-- Never erase an upcoming swing 180ms early on unrelated Helix/creep ticks! Only consume if at impact or matching damage.
					local at_impact = now >= (sw.hit_at - 0.03) and now <= (sw.hit_at + 0.25)
					local dmg_match = now >= (sw.hit_at - 0.12) and delta >= ((sw.dmg or 100) * 0.65)
					if at_impact or dmg_match or now > sw.expire_at then
						local rhy = state.enemy_rhythm[k]
						if rhy then
							rhy.last_landed_at = now
							rhy.next_hit_at = now + rhy.period
						end
						state.enemy_swings[k] = nil
					end
				end
			end
			if delta >= 6 then
				state.last_damage_at = now
				state.last_combat_at = now
			end
		end
	end
	if not state.dot_active then
		state.dot_dps = 0
		state.last_dot_tick_dmg = 0
	end
	state.last_hp = hp
	state.last_hp_time = now

	local ice_blast = false
	local dot_cnt = 0
	local fastest_iv = 1.5
	local active_dots = {}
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
					local c_t = (Modifier.GetCreationTime and Modifier.GetCreationTime(m)) or nil
					local prev = state.dot_timers[mn]
					local anchor = (c_t and c_t > 0 and c_t <= now) and c_t or (prev and prev.anchor or now)
					active_dots[mn] = { iv = iv, anchor = anchor }
				end
			end
		end
	end
	state.ice_blast_active = ice_blast
	state.dot_active = dot_cnt > 0
	state.dot_count = dot_cnt
	state.dot_fastest_iv = fastest_iv
	state.dot_timers = active_dots
	state.heal_mult = H.get_heal_mult(me)
	if dot_cnt > 0 then
		state.last_combat_at = now
	end
end

function H.scan_threats(me, now, force_scan)
	local hp = Entity.GetHealth(me) or 0
	-- Throttle heavy threat scan slightly only when far above threshold
	if (not force_scan) and hp > (state.dyn_thr + 280) and (now - state.last_scan_at) < 0.03 then
		return state.last_enemy_near, state.last_melee_dmg, state.last_melee_eta, state.last_safe_off
	end
	state.last_scan_at = now

	local mp = Entity.GetAbsOrigin(me)
	if not mp then return false, 0, math.huge, false end

	local scan_r = 1150
	local ping_out = H.ping_out()
	local ping_in = H.ping_in()
	local rtt = ping_out + ping_in
	local frame_dt = H.frame_dt()
	local tick_dt = (GlobalVars and GlobalVars.GetIntervalPerTick and GlobalVars.GetIntervalPerTick()) or 0.0333
	local toggle_win = H.clamp(tick_dt + frame_dt + (ui.pipeline:Get() and (ping_out + 0.035) or rtt), 0.04, 0.45)
	local recover_win = K.ABUSE_RECOVER + ping_in + toggle_win

	local function hold_res(kind, mult)
		local prev = state.hold_res[kind]
		if not prev or mult >= prev.v or (now - prev.t) > 0.35 or now < prev.t then
			state.hold_res[kind] = { v = mult, t = now }
			return mult
		end
		return prev.v
	end
	local base_arm_m = H.armor_mult(me)
	local eff_arm_m = base_arm_m
	if H.has_armlet_mod(me) and NPC.GetPhysicalArmorValue then
		local off_armor = (NPC.GetPhysicalArmorValue(me, false) or 0) - (state.is_sabatons and 5 or 4)
		local off_arm_m = 1.0 - (0.06 * off_armor) / (1.0 + 0.06 * math.abs(off_armor))
		if off_arm_m > eff_arm_m then
			eff_arm_m = off_arm_m
		end
	end
	local arm_m = hold_res("phys", eff_arm_m)
	local mag_m = hold_res("magic", H.magic_mult(me))
	local pure_m = 1.0
	if NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_MAGIC_IMMUNE) then mag_m = math.min(mag_m, 0.45) end
	if NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_ATTACK_IMMUNE) then arm_m = 0 end
	if NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE) then arm_m, mag_m, pure_m = 0, 0, 0 end
	local my_hull = (NPC.GetHullRadius and NPC.GetHullRadius(me)) or 24
	local blk = H.get_damage_block(me)
	local shield_absorb = H.get_shield_absorb(me)
	local ready_sustain = H.get_ready_sustain_pool(me, shield_absorb)
	state.ready_sustain = ready_sustain

	local threats = {}
	local close_enemies = {}
	local total_burst = 0
	local active_burst = 0
	local cycle_pressure = 0
	local immediate_burst = 0
	local max_close_hit = 0
	local max_instant_nuke = 0
	local max_single = 0
	local axe_floor = 0
	local melee_incoming_dmg = 0
	local melee_min_eta = math.huge
	local enemy_near = false
	local safe_for_off = true
	local has_bash_threat = false
	local has_disable_threat = false
	local has_axe_helix = false
	local enemy_aura_dps = 0
	local hero_cnt = 0
	local focus_cnt = 0
	local seen_idx = {}

	local function eval_ability_dmg(ab, an, s_amp)
		local raw_s = 0
		local key = K.ABILITY_DMG[an]
		if key then
			raw_s = Ability.GetLevelSpecialValueFor(ab, key) or 0
		end
		if raw_s <= 0 then
			local dc = K.DANGEROUS_CASTS[an]
			if dc and dc.dmg_key then
				raw_s = Ability.GetLevelSpecialValueFor(ab, dc.dmg_key) or 0
			end
		end
		if raw_s <= 0 and Ability.GetDamage then
			raw_s = Ability.GetDamage(ab) or 0
		end
		if raw_s <= 0 then
			for k = 1, #K.DMG_KEYS do
				local v = Ability.GetLevelSpecialValueFor(ab, K.DMG_KEYS[k])
				if v and v > raw_s then
					raw_s = v
				end
			end
		end
		if raw_s <= 0 then
			local dc = K.DANGEROUS_CASTS[an]
			if dc then raw_s = dc.base or 0 end
		end
		if raw_s <= 0 then return 0 end

		raw_s = raw_s * (1.0 + (s_amp or 0))
		local dmg_t = Ability.GetDamageType and Ability.GetDamageType(ab)
		if Enum and Enum.DamageTypes then
			if dmg_t == Enum.DamageTypes.DAMAGE_TYPE_PURE then
				return raw_s * pure_m
			elseif dmg_t == Enum.DamageTypes.DAMAGE_TYPE_PHYSICAL then
				return raw_s * arm_m
			end
		end
		local dc = K.DANGEROUS_CASTS[an]
		if dc and dc.kind == "pure" then return raw_s * pure_m end
		if dc and dc.kind == "phys" then return raw_s * arm_m end
		return raw_s * mag_m
	end

	-- 1. Scan Heroes, Illusions, Creeps, Summons & Roshan
	local units = Entity.GetUnitsInRadius and Entity.GetUnitsInRadius(me, scan_r, Enum.TeamType.TEAM_ENEMY) or nil
	if not units then
		units = Heroes.InRadius(mp, scan_r, Entity.GetTeamNum(me), Enum.TeamType.TEAM_ENEMY)
	end
	if units then
		for i = 1, #units do
			local u = units[i]
			if u and Entity.IsAlive(u) and not Entity.IsDormant(u) and not Entity.IsSameTeam(me, u) then
				local idx = Entity.GetIndex(u)
				if not seen_idx[idx] then
					seen_idx[idx] = true
					local up = Entity.GetAbsOrigin(u)
					if up then
						local d = H.dist2d(mp, up)
						if d <= scan_r then
							local is_hero = NPC.IsHero(u)
							local is_illu = NPC.IsIllusion(u)
							local is_tower = NPC.IsTower(u)
							local is_rosh = NPC.IsRoshan and NPC.IsRoshan(u)
							local cant_act = NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_STUNNED)
								or NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_HEXED)
							local disarmed = NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_DISARMED)
							local silenced = NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_SILENCED)

							local u_hull = (NPC.GetHullRadius and NPC.GetHullRadius(u)) or 24
							local atk_r = (NPC.GetAttackRange(u) or 150) + (NPC.GetAttackRangeBonus(u) or 0) + u_hull + my_hull
							local move_spd = (NPC.GetMoveSpeed and NPC.GetMoveSpeed(u)) or 330
							local aps = (NPC.GetAttacksPerSecond and NPC.GetAttacksPerSecond(u)) or 1.0
							local t_reach = math.max(0, (d - atk_r) / math.max(100, move_spd))
							local t_active = math.max(0, recover_win - t_reach)

							local illu_mult = 1.0
							if is_illu then
								illu_mult = 0.42
								local imods = NPC.GetModifiers(u)
								if imods then
									for m_i = 1, #imods do
										local iab = Modifier.GetAbility and Modifier.GetAbility(imods[m_i])
										local ian = iab and Ability.GetName(iab)
										local idef = ian and K.ILLUSIONS[ian]
										if idef then
											local ik = idef.key or (NPC.IsRanged(u) and idef.ranged or idef.melee)
											local ipct = Ability.GetLevelSpecialValueFor(iab, ik) or -58
											illu_mult = math.max(0.08, idef.abs and (ipct / 100.0) or ((100 + ipct) / 100.0))
											break
										end
									end
								end
							end

							local s_amp = (is_hero and not is_illu) and H.spell_amp(u) or 0
							local single_atk, burst_atk, u_bash, clean_hit = H.unit_hit_damage(u, me, arm_m, mag_m, blk, s_amp, illu_mult)
							local phys_hit = clean_hit or single_atk
							if u_bash and d <= (atk_r + 220) then
								has_bash_threat = true
							end

							local can_hit_soon = (not cant_act) and (not disarmed) and (d <= atk_r + 160 or t_active > 0.15)
							local attacking_me = (not cant_act) and (not disarmed) and NPC.IsAttacking(u) and d <= (atk_r + 95) and H.is_facing_pos(u, mp, 0.38)
							if (is_hero or is_tower or is_rosh) and not is_illu and not cant_act and not disarmed and d <= (atk_r + 95) then
								close_enemies[#close_enemies + 1] = {
									unit = u,
									idx = idx,
									dmg = clean_hit or single_atk,
									burst = burst_atk,
									is_ranged = NPC.IsRanged(u),
									atk_r = atk_r,
									aps = aps,
									attacking = attacking_me,
								}
							end
							if is_hero or is_tower or is_rosh or attacking_me or d <= 520 then
								safe_for_off = false
							end
							if is_hero or is_tower or is_rosh or attacking_me or d <= 420 then
								enemy_near = true
							end
							if (is_hero or is_tower or is_rosh) and not is_illu and not cant_act and not disarmed and d <= (atk_r + 220) then
								local eff_close = clean_hit or single_atk
								if eff_close > max_close_hit then max_close_hit = eff_close end
							end
							if attacking_me then
								state.last_combat_at = now
								if not NPC.IsRanged(u) and ui.melee_sync:Get() then
									melee_incoming_dmg = melee_incoming_dmg + (clean_hit or single_atk)
									-- Keep active swing alive while NPC.IsAttacking(u) is still true until impact consumes it or animation ends!
									local sw = state.enemy_swings[idx]
									if sw then
										if now <= (sw.hit_at + 0.14) then
											local sw_eta = math.max(0.03, sw.hit_at - now)
											if sw_eta < melee_min_eta then
												melee_min_eta = sw_eta
											end
										else
											state.enemy_swings[idx] = nil
										end
									end
								end
							end

							-- Hero spell & item burst potential across slots 0..23 + Dagons (scaled by Spell Amp + Mana + Approach!)
							local best_spell1, best_spell2, cast_active_dmg, instant_spell_nuke = 0, 0, 0, 0
							if is_hero and not is_illu and not cant_act then
								hero_cnt = hero_cnt + 1
								if attacking_me or d <= 680 then
									focus_cnt = focus_cnt + 1
								end
								if not silenced then
									for s = 0, 23 do
										local ab = NPC.GetAbilityByIndex(u, s)
										if ab and Ability.GetLevel(ab) > 0 and Ability.GetCooldown(ab) <= 0.45
											and (not Ability.IsOwnersManaEnough or Ability.IsOwnersManaEnough(ab)) then
											local an = Ability.GetName(ab)
											if an and not K.NUKE_SKIP[an] then
												if an == "axe_culling_blade" and ui.anti_axe:Get() then
													local lvl = H.clamp(Ability.GetLevel(ab), 1, 3)
													local dunk = Ability.GetLevelSpecialValueFor(ab, "damage") or K.AXE_DUNK_THR[lvl] or 350
													local c_rng = (Ability.GetCastRange and Ability.GetCastRange(ab)) or 175
													if d <= math.max(550, c_rng + 350) then
														local af = dunk + 65 + (rtt * 140)
														if af > axe_floor then axe_floor = af end
													end
													if ui.melee_sync:Get() and d <= (c_rng + 180) and Ability.IsInAbilityPhase(ab) and H.is_facing_pos(u, mp, 0.40) then
														local cp = Ability.GetCastPoint(ab) or 0.30
														local ckey = idx .. "_" .. an
														if not state.cast_threats[ckey] then
															state.cast_threats[ckey] = {
																unit = u, name = an, dmg = dunk,
																hit_at = now + cp, expire_at = now + cp + 0.25, is_stun = true,
															}
														end
													end
												else
													local info = K.DANGEROUS_CASTS[an]
													local c_rng = (Ability.GetCastRange and Ability.GetCastRange(ab)) or (info and info.range) or 0
													if c_rng <= 0 and info then c_rng = info.range or 700 end
													local eff_rng = math.max(280, c_rng + move_spd * 0.35 + 120)
													if d <= eff_rng then
														local mit_s = eval_ability_dmg(ab, an, s_amp)
														if mit_s >= 40 then
															local is_casting_now = Ability.IsInAbilityPhase(ab) and H.is_facing_pos(u, mp, 0.40)
															if is_casting_now then
																cast_active_dmg = math.max(cast_active_dmg, mit_s)
															end
															if mit_s > best_spell1 then
																best_spell2 = best_spell1
																best_spell1 = mit_s
															elseif mit_s > best_spell2 then
																best_spell2 = mit_s
															end
															local cp = (Ability.GetCastPoint and Ability.GetCastPoint(ab)) or 0.30
															if cp <= 0.15 and d <= math.max(320, c_rng + 90) and mit_s > instant_spell_nuke then
																instant_spell_nuke = mit_s
															end
															if ui.melee_sync:Get() and is_casting_now then
																local ckey = idx .. "_" .. an
																if not state.cast_threats[ckey] then
																	state.cast_threats[ckey] = {
																		unit = u,
																		name = an,
																		dmg = mit_s,
																		hit_at = now + cp,
																		expire_at = now + cp + 0.25,
																		is_stun = K.STUN_THREATS[an] == true,
																	}
																end
															end
														end
													end
												end
											end
										end
									end
								end
								local it_b1, it_b2, it_dis, it_aura_dps, eb_amp, _, it_instant = H.eval_enemy_items(u, me, d, move_spd, s_amp, arm_m, mag_m)
								if it_instant and it_instant > instant_spell_nuke then
									instant_spell_nuke = it_instant
								end
								if it_instant and eb_amp > 1.0 then
									instant_spell_nuke = instant_spell_nuke * 1.15
								end
								if it_dis then has_disable_threat = true end
								enemy_aura_dps = enemy_aura_dps + it_aura_dps
								local item_nukes = { it_b1, it_b2 }
								for ni = 1, 2 do
									local iv = item_nukes[ni]
									if iv > 0 then
										if iv > best_spell1 then
											best_spell2 = best_spell1
											best_spell1 = iv
										elseif iv > best_spell2 then
											best_spell2 = iv
										end
									end
								end
								if eb_amp > 1.0 then
									best_spell1 = best_spell1 * 1.15
								end
							end

							local spell_combo = best_spell1 + (best_spell2 * 0.60)
							local unit_threat = 0
							local unit_imm = 0
							if is_hero and not is_illu then
								local n_hits = 0
								if can_hit_soon then
									if d <= (atk_r + 120) then
										local w_atk = attacking_me and 1.0 or 0.85
										n_hits = 1.0 + math.floor(aps * t_active) * w_atk
									else
										n_hits = math.max(0, aps * t_active * 0.65)
									end
								end
								local atk_threat = burst_atk * math.min(3.5, n_hits)
								unit_threat = atk_threat + (spell_combo * (attacking_me and 0.65 or 0.50)) + cast_active_dmg * 0.45
								local cyc_atk = (d <= atk_r + 140) and (single_atk * math.max(1.0, aps * math.max(0, recover_win - 0.12)) * (attacking_me and 1.0 or 0.55)) or 0
								cycle_pressure = cycle_pressure + cyc_atk + cast_active_dmg + (attacking_me and best_spell1 * 0.25 or 0)
								-- Immediate toggle-gap threat: active swings, close hitters, instant/facing nukes & live spell casts
								local imm_atk = attacking_me and burst_atk or ((d <= atk_r + 110 and not disarmed and not cant_act) and (phys_hit * 0.65) or 0)
								local imm_spell = math.max(cast_active_dmg, instant_spell_nuke, (d <= 700 and H.is_facing_pos(u, mp, 0.42)) and (best_spell1 * 0.55) or 0)
								if instant_spell_nuke > max_instant_nuke then
									max_instant_nuke = instant_spell_nuke
								end
								unit_imm = imm_atk + imm_spell
							elseif is_tower or is_rosh then
								if can_hit_soon or d <= (atk_r + 90) then
									local n_hits = math.max(1.0, aps * recover_win * 0.9)
									unit_threat = phys_hit * math.min(2.2, n_hits)
									cycle_pressure = cycle_pressure + phys_hit * (NPC.IsAttacking(u) and 1.0 or 0.60)
									if NPC.IsAttacking(u) or d <= (atk_r + 40) then
										unit_imm = phys_hit
									end
								end
							elseif is_illu then
								if can_hit_soon then
									local n_hits = math.max(1.0, aps * t_active * 0.75)
									unit_threat = phys_hit * math.min(2.5, n_hits)
									if attacking_me or d <= atk_r + 60 then
										unit_imm = phys_hit * 0.85
										cycle_pressure = cycle_pressure + phys_hit * 0.70
									end
								end
							else
								if attacking_me or d <= (atk_r + 90) then
									unit_threat = phys_hit * 0.85
									if attacking_me then
										unit_imm = phys_hit * 0.85
										cycle_pressure = cycle_pressure + phys_hit * 0.55
									end
								end
							end

							if is_hero and not is_illu and d <= 335 then
								local helix = NPC.GetAbility and NPC.GetAbility(u, "axe_counter_helix")
								if helix and Ability.GetLevel(helix) > 0 and not NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_PASSIVES_DISABLED) then
									has_axe_helix = true
									if Ability.GetCooldown(helix) <= 0.45 then
										local hd = Ability.GetLevelSpecialValueFor(helix, "damage") or 165
										immediate_burst = immediate_burst + hd * 0.85
										if (phys_hit + hd) > max_close_hit then
											max_close_hit = phys_hit + hd
										end
									end
								end
							end
							if unit_threat >= 18 then
								local contrib = attacking_me and unit_threat or (unit_threat * ((is_hero or is_tower or is_rosh) and 0.85 or 0.60))
								total_burst = total_burst + contrib
								local act_w = (attacking_me or (cast_active_dmg and cast_active_dmg > 0)) and 1.0 or ((d <= atk_r + 120) and 0.65 or 0.40)
								active_burst = active_burst + (contrib * act_w)
								immediate_burst = immediate_burst + unit_imm
								if math.max(unit_threat, burst_atk) > max_single then
									max_single = math.max(unit_threat, burst_atk)
								end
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
	end

	-- 2. Smart enemy Towers scan using Towers.InRadius & tower_busy check!
	local function is_tower_busy(t_ent)
		if NPC.IsAttacking(t_ent) and H.is_facing_pos(t_ent, mp, 0.55) then return false end
		local t_rng = (NPC.GetAttackRange(t_ent) or 700) + (NPC.GetAttackRangeBonus(t_ent) or 0) + (NPC.GetHullRadius(t_ent) or 80)
		local around = Entity.GetUnitsInRadius and Entity.GetUnitsInRadius(t_ent, t_rng, Enum.TeamType.TEAM_ENEMY) or nil
		if around then
			for ai = 1, #around do
				local au = around[ai]
				if au and Entity.IsAlive(au) and NPC.IsCreep(au) and not NPC.IsHero(au) then
					return true
				end
			end
		end
		return false
	end
	local towers_list = (Towers and type(Towers.InRadius) == "function")
		and Towers.InRadius(mp, 920, Entity.GetTeamNum(me), Enum.TeamType.TEAM_ENEMY)
		or (NPCs and type(NPCs.InRadius) == "function" and NPCs.InRadius(mp, 920, Entity.GetTeamNum(me), Enum.TeamType.TEAM_ENEMY))
	if towers_list then
		for i = 1, #towers_list do
			local n = towers_list[i]
			if n and Entity.IsAlive(n) and NPC.IsTower(n) then
				local idx = Entity.GetIndex(n)
				local t_hull = (NPC.GetHullRadius and NPC.GetHullRadius(n)) or 80
				local t_reach = (NPC.GetAttackRange(n) or 700) + (NPC.GetAttackRangeBonus(n) or 0) + t_hull + my_hull + 100
				local d = H.dist2d(mp, Entity.GetAbsOrigin(n))
				if d <= t_reach and not is_tower_busy(n) then
					enemy_near = true
					safe_for_off = false
					if not seen_idx[idx] then
						seen_idx[idx] = true
						local t_dmg = math.max(0, ((NPC.GetTrueMaximumDamage and NPC.GetTrueMaximumDamage(n)) or 115) * arm_m - blk * 0.5)
						total_burst = total_burst + t_dmg
						active_burst = active_burst + (NPC.IsAttacking(n) and t_dmg or t_dmg * 0.65)
						if t_dmg > max_close_hit then max_close_hit = t_dmg end
						if t_dmg > max_single then max_single = t_dmg end
						threats[#threats + 1] = { name = "Tower", dmg = math.floor(t_dmg + 0.5), active = NPC.IsAttacking(n) }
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
	state.last_hero_cnt = hero_cnt
	state.last_total_burst = total_burst
	state.last_max_single = max_single
	local obs_floor = ((now - (state.obs_hit_at or -99)) <= 3.5 and (state.obs_hit_b or 0) > 0)
		and math.min(state.obs_hit_a or 0, state.obs_hit_b or 0) or 0
	if obs_floor > max_close_hit * 1.12 then
		max_close_hit = math.max(max_close_hit, obs_floor)
	end
	state.max_close_hit = max_close_hit
	state.enemy_close = close_enemies
	state.has_bash_threat = has_bash_threat
	state.has_axe_helix = has_axe_helix

	-- 4. Exact Dual-Threshold Formula:
	--    Auto Calculation ON -> capped strictly at 500 HP (Armlet max bonus +550 HP)
	--    Auto Calculation OFF -> strictly uses manual ui.hp_thr slider (100..500 HP)
	local is_huskar = ui.huskar_mode:Get() and NPC.GetUnitName(me) == "npc_dota_hero_huskar"
	local raw_thr
	local raw_protect
	local is_auto = ui.auto_thr:Get()

	if is_auto then
		local single_max = math.max(max_close_hit, melee_incoming_dmg, max_instant_nuke * 0.90)
		local auto_floor = is_huskar and 140 or 200
		local auto_cap = (is_huskar and (axe_floor > 0 or single_max >= 300)) and 480 or (is_huskar and 400 or 500)
		local dot_win_dmg = state.dot_active and math.max(25 * state.dot_count, state.dot_dps * 0.55) or 0
		local aura_pad = enemy_aura_dps * 0.55
		local m_pad = math.floor(38 + 160 * rtt + 220 * frame_dt + dot_win_dmg + aura_pad + 0.5)
		local raw_calc = math.max(
			auto_floor,
			single_max * 0.95 + m_pad,
			130 + 0.45 * immediate_burst
		)
		local toggle_calc = math.ceil(raw_calc / 10) * 10
		if axe_floor > 0 then
			toggle_calc = math.max(toggle_calc, math.ceil(math.min(500, axe_floor * 0.90) / 10) * 10)
		end
		raw_thr = H.clamp(toggle_calc, auto_floor, auto_cap)

		local focus_extra = 55 * math.max(0, focus_cnt - 1) + (has_bash_threat and 75 or 0) + (has_disable_threat and 110 or 0)
		local surv_calc = math.floor(math.max(total_burst, cycle_pressure * 1.15) + m_pad + focus_extra - shield_absorb + 0.5)
		raw_protect = H.clamp(surv_calc, 280, 1600)
	else
		local manual_t = H.clamp(ui.hp_thr:Get() or 280, 100, 500)
		raw_thr = manual_t
		raw_protect = manual_t
	end

	local hold_sec = is_auto and 0.30 or 0
	if raw_thr >= state.peak_thr or hold_sec == 0 or (now - state.peak_thr_at) >= hold_sec then
		state.peak_thr = raw_thr
		state.peak_thr_at = now
		state.dyn_thr = raw_thr
	else
		state.dyn_thr = state.peak_thr
	end
	if raw_protect >= state.peak_protect or hold_sec == 0 or (now - state.peak_protect_at) >= hold_sec then
		state.peak_protect = raw_protect
		state.peak_protect_at = now
		state.protect_thr = raw_protect
	else
		state.protect_thr = state.peak_protect
	end

	-- 5. Calibrated Survival Chance % (Accounts for enemy items, burst, Hex/Bash disables, DoT/Aura & Shields/Heals)
	if state.ice_blast_active then
		state.survival_pct = 8
	elseif #threats == 0 and (not state.dot_active) and enemy_aura_dps < 5 then
		state.survival_pct = 99
	else
		local hp_cushion = math.min(180, math.max(0, hp - state.dyn_thr) * 0.25)
		local armlet_cap = math.max(500, (state.armlet_bonus_hp or 550) - 40)
		local eff_sustain = armlet_cap + (ready_sustain * 0.78) + hp_cushion
		local dot_threat = (state.dot_active and math.max(95 + state.dot_count * 45, state.dot_dps * 0.65) or 0) + enemy_aura_dps * 0.65
		local cycle_threat = math.max(cycle_pressure, active_burst * 0.75, immediate_burst * 0.88, total_burst * 0.44, dot_threat)
		local ratio = cycle_threat / math.max(1, eff_sustain)
		local base_c = 100 / (1 + math.exp(4.8 * (ratio - 1.00)))
		local lat_pen = H.clamp(
			1.0 - math.max(0, (rtt - 0.10) * 0.85) - (has_bash_threat and 0.12 or 0) - (has_disable_threat and 0.18 or 0),
			0.38,
			1.0
		)
		if state.dot_active and state.dot_fastest_iv <= 0.25 then
			lat_pen = lat_pen * 0.85
		end
		if max_close_hit >= (500 + ready_sustain) then
			base_c = math.min(base_c, 22)
		end
		state.survival_pct = H.clamp(math.floor(base_c * lat_pen + 0.5), 10, 95)
	end

	state.last_enemy_near = enemy_near
	state.last_melee_dmg = melee_incoming_dmg
	state.last_melee_eta = melee_min_eta
	state.last_safe_off = safe_for_off
	return enemy_near, melee_incoming_dmg, melee_min_eta, safe_for_off
end

function H.update_projectiles_and_casts(me, now)
	local mp = Entity.GetAbsOrigin(me)
	local soonest_eta = math.huge
	local soonest_dmg = 0
	local total_soon_dmg = 0
	local any_proj = false

	-- Advance targeted projectiles (expire quickly after landing so no ghost blocks!)
	for key, pr in pairs(state.projs) do
		if now > (pr.created_at + 5.0) or (now - pr.impact_at) > 0.025 then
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
-- Core Frame-0 Unified Pipelined Armlet Toggle Execution (attempt_id + os.clock)
-- ============================================================================
function H.start_abuse_toggle(me, armlet, is_on, now, reason, allow_break_rec)
	if state.toggle_fsm ~= nil then
		H.dbg_gate("fsm_busy", "skip " .. tostring(reason) .. " fsm=" .. tostring(state.toggle_fsm))
		return false
	end
	local clk = os.clock()
	local fdt = H.frame_dt()
	local rtt = H.rtt()
	if (clk - state.last_order_clk) < 0.020 then return false end
	if not H.can_toggle_now(me, armlet) then
		H.dbg_gate("cant_toggle", "blocked can_toggle_now on " .. tostring(reason))
		return false
	end

	if not is_on then
		local cd = Ability.GetCooldown(armlet) or 0
		if cd > 0.005 then
			H.dbg_gate("cd_on", string.format("skip ON [%s] cd=%.3f HP=%d", tostring(reason), cd, Entity.GetHealth(me) or 0))
			return false
		end
		-- Armlet is OFF -> single instant toggle ON (+550/+660 HP over 0.60s!), wait ack WITHOUT blind Watchdog re-toggle!
		if H.send_armlet_toggle(me, armlet) then
			state.toggle_attempt = state.toggle_attempt + 1
			state.re_on_sent_attempt = state.toggle_attempt
			state.toggle_fsm = "auto_on_wait"
			state.toggle_on_at = now
			state.toggle_on_clk = clk
			state.ramp_until = now + K.RAMP_TIME
			state.watchdog_until = now + math.max(0.24, rtt + fdt * 2 + 0.14)
			state.watchdog_until_clk = clk + math.max(0.24, rtt + fdt * 2 + 0.14)
			state.last_order_at = now
			state.last_order_clk = clk
			state.last_toggle_flash_at = now
			state.last_toggle_reason = reason or "ON"
			H.dbg("Armlet ON [" .. tostring(reason) .. "] HP=" .. tostring(Entity.GetHealth(me)))
			return true
		end
		return false
	end

	-- Armlet is ON -> NEVER turn OFF under AA Ice Blast!
	if ui.anti_aa:Get() and state.ice_blast_active then
		H.dbg_gate("ice_blast", "Blocked OFF toggle: AA Ice Blast active!")
		return false
	end

	-- Protect active 0.60s HP ramp unless a genuine fresh POST_HIT breaks recovery safely
	local rec_rem = (state.recover_until_clk or 0) - clk
	if (not allow_break_rec) and rec_rem > 0 then
		H.dbg_gate("ramp_rec", string.format("skip OFF [%s] ramp=%.3fs HP=%d", tostring(reason), rec_rem, Entity.GetHealth(me) or 0))
		return false
	end

	-- Real Dota 2 cooldown gate (never turn OFF while item cooldown > 0)
	local cd = Ability.GetCooldown(armlet) or 0
	if cd > 0.005 then
		H.dbg_gate("cd", string.format("skip OFF [%s] cd=%.3f HP=%d", tostring(reason), cd, Entity.GetHealth(me) or 0))
		return false
	end

	-- Send OFF now; RE-ON fires via unified H.complete_re_on (from OnFrame / OnUpdate / OnModifierDestroy)
	if H.send_armlet_toggle(me, armlet) then
		state.toggle_attempt = state.toggle_attempt + 1
		state.re_on_sent_attempt = 0
		state.watchdog_retries = 0
		state.saw_off_ack = false
		state.toggle_fsm = "need_re_on"
		state.toggle_off_at = now
		state.toggle_off_clk = clk
		local tick_dt = (GlobalVars and GlobalVars.GetIntervalPerTick and GlobalVars.GetIntervalPerTick()) or 0.0333
		-- Clear Dota 2 item_armlet toggle_cooldown (0.036s) across 2 server ticks even under ping/tick skew
		local pipe_gap = math.max(0.068, tick_dt * 2 + 0.002)
		local gap_s = ui.pipeline:Get() and pipe_gap or (rtt + fdt)
		state.re_on_due_at = now + gap_s
		state.re_on_due_clk = clk + gap_s
		state.last_order_at = now
		state.last_order_clk = clk
		state.last_toggle_flash_at = now
		state.last_toggle_reason = reason or "ABUSE"
		H.dbg("Armlet OFF->ON #" .. tostring(state.toggle_attempt) .. " [" .. tostring(reason) .. "] HP=" .. tostring(Entity.GetHealth(me)) .. " thr=" .. tostring(state.dyn_thr))
		return true
	end
	return false
end

function H.complete_re_on(me, armlet, is_on, now, src_tag)
	if state.toggle_fsm ~= "need_re_on" then return false end
	if state.re_on_sent_attempt == state.toggle_attempt then return false end
	local clk = os.clock()
	local rtt = H.rtt()
	local tick_dt = (GlobalVars and GlobalVars.GetIntervalPerTick and GlobalVars.GetIntervalPerTick()) or 0.0333
	local elapsed_off = clk - (state.toggle_off_clk or 0)
	local mod_ready = (src_tag == "MOD_DESTROY") and ((rtt >= 0.048 and elapsed_off >= 0.046) or elapsed_off >= math.max(0.067, tick_dt * 2 + 0.001))
	local ready_pipe = ui.pipeline:Get() and elapsed_off >= math.max(0.067, tick_dt * 2 + 0.001) and clk >= state.re_on_due_clk
	local ready_nonpipe = (not ui.pipeline:Get()) and (not is_on) and elapsed_off >= (rtt + H.frame_dt())
	if mod_ready or ready_pipe or ready_nonpipe then
		if H.can_toggle_now(me, armlet) then
			if H.send_armlet_toggle(me, armlet) then
				local fdt = H.frame_dt()
				local rtt = H.rtt()
				state.re_on_sent_attempt = state.toggle_attempt
				state.watchdog_retries = 0
				state.saw_off_ack = (not H.has_armlet_mod(me))
				state.toggle_fsm = "watchdog_on"
				state.toggle_on_at = now
				state.toggle_on_clk = clk
				state.ramp_until = now + K.RAMP_TIME
				-- Allow full +550/+660 HP Armlet strength ramp (0.60s) before starting another OFF->ON cycle!
				state.recover_until_clk = clk + 0.59
				local wd_wait = math.max(0.11, rtt + fdt * 2 + 0.06)
				state.watchdog_until = now + wd_wait
				state.watchdog_until_clk = clk + wd_wait
				state.last_order_at = now
				state.last_order_clk = clk
				H.dbg("Armlet RE-ON #" .. tostring(state.toggle_attempt) .. " [" .. tostring(src_tag or "FRAME") .. "] dt=" .. string.format("%.3fs", elapsed_off))
				return true
			end
		end
	end
	return false
end

function H.tick_toggle_fsm(me, armlet, is_on, now)
	local clk = os.clock()
	local fdt = H.frame_dt()
	local rtt = H.rtt()
	if state.toggle_fsm == "need_re_on" then
		if H.complete_re_on(me, armlet, is_on, now, "FRAME") then
			return true
		end
		local elapsed_off = clk - (state.toggle_off_clk or 0)
		if is_on and elapsed_off > (rtt + 0.14) then
			state.toggle_fsm = "watchdog_on"
			state.re_on_sent_attempt = state.toggle_attempt
			state.toggle_on_clk = clk
			state.watchdog_until = now + rtt + fdt * 2 + 0.045
			state.watchdog_until_clk = clk + rtt + fdt * 2 + 0.045
		elseif (not is_on) and elapsed_off > 0.75 then
			state.toggle_fsm = "watchdog_on"
			state.re_on_sent_attempt = state.toggle_attempt
			state.toggle_on_clk = clk
			state.watchdog_until_clk = clk
		end
		return true
	elseif state.toggle_fsm == "auto_on_wait" then
		local cd = Ability.GetCooldown(armlet) or 0
		local has_mod = H.has_armlet_mod(me)
		-- Unlock strictly when server confirms Armlet is ON (`has_mod` or `is_on and cd > 0.04`)!
		if has_mod or (is_on and cd > 0.04) then
			state.toggle_fsm = nil
			return false
		end
		if clk >= state.watchdog_until_clk then
			state.toggle_fsm = nil
			return false
		end
		return true
	elseif state.toggle_fsm == "watchdog_on" then
		local cd = Ability.GetCooldown(armlet) or 0
		local has_mod = H.has_armlet_mod(me)
		if not has_mod then
			state.saw_off_ack = true
		end
		local ack_elapsed = clk - (state.toggle_on_clk or 0)
		-- Never unlock early on stale pre-OFF has_mod! Require fresh cd > 0.04 OR saw_off_ack/RTT-confirmed has_mod.
		if (has_mod and cd > 0.04) or (has_mod and (state.saw_off_ack or ack_elapsed >= math.max(0.085, rtt + 0.045))) then
			state.toggle_fsm = nil
			return false
		end
		if clk >= state.watchdog_until_clk then
			-- Server truth is has_mod: if still OFF, retry unconditionally (up to 3x, ignoring client tog_state desync)!
			if (not has_mod) and (state.watchdog_retries or 0) < 3 and H.can_toggle_now(me, armlet) and cd <= 0.005 then
				state.watchdog_retries = (state.watchdog_retries or 0) + 1
				state.watchdog_retried_attempt = state.toggle_attempt
				H.send_armlet_toggle(me, armlet)
				state.toggle_on_at = now
				state.toggle_on_clk = clk
				state.ramp_until = now + K.RAMP_TIME
				state.recover_until_clk = clk + 0.59
				local wd_wait = math.max(0.11, rtt + fdt * 2 + 0.05)
				state.watchdog_until = now + wd_wait
				state.watchdog_until_clk = clk + wd_wait
				state.last_order_at = now
				state.last_order_clk = clk
				H.dbg("Armlet Watchdog #" .. tostring(state.toggle_attempt) .. " (try " .. tostring(state.watchdog_retries) .. "): recovered stuck-OFF -> ON!")
				return true
			end
			if (not has_mod) and cd > 0.005 and ack_elapsed < 0.72 then
				H.dbg_gate("wd_cd", string.format("Watchdog waiting cd=%.3fs while OFF", cd))
				return true
			end
			state.toggle_fsm = nil
			return false
		end
		-- LOCK further toggle triggers strictly until server confirms Armlet ON!
		return true
	end
	return false
end

function H.collect_imminent_hits(me, now)
	local hits = {}
	local mp = Entity.GetAbsOrigin(me)

	if ui.proj_sync:Get() then
		for key, pr in pairs(state.projs) do
			local eta = pr.impact_at - now
			if eta >= -0.025 and eta <= 0.68 and ((pr.dmg or 0) > 10 or pr.is_stun) then
				hits[#hits + 1] = { eta = math.max(0, eta), dmg = pr.dmg or 0, src = "proj", is_stun = pr.is_stun == true }
			end
		end
		if mp then
			local hull = (NPC.GetHullRadius(me) or 24) + 32
			for key, lp in pairs(state.linear_projs) do
				local elapsed = math.max(0, now - lp.created_at)
				local cur_pos = lp.origin + lp.dir:Scaled(elapsed * lp.speed)
				local rem_d = lp.dist - H.dist2d(lp.origin, cur_pos)
				if rem_d > 0 then
					local end_pos = cur_pos + lp.dir:Scaled(rem_d)
					local perp_d, seg_t = H.point_to_segment_dist2d(mp, cur_pos, end_pos)
					if perp_d <= (lp.radius + hull) then
						local eta = (seg_t * rem_d) / math.max(1, lp.speed)
						if eta >= -0.025 and eta <= 0.60 then
							hits[#hits + 1] = { eta = math.max(0, eta), dmg = H.mitigate(me, 260, "magic"), src = "lproj" }
						end
					end
				end
			end
		end
		local mods = NPC.GetModifiers(me)
		if mods then
			for i = 1, #mods do
				local m = mods[i]
				local mn = Modifier.GetName(m)
				local info = mn and K.DELAYED_NUKE_MODS[mn]
				if info then
					local rem = (Modifier.GetDieTime(m) or 0) - now
					if rem > 0 and rem <= 0.65 then
						hits[#hits + 1] = { eta = rem, dmg = H.mitigate(me, info.dmg, info.kind), src = "delay" }
					end
				end
			end
		end
	end

	if ui.melee_sync:Get() then
		for idx, ct in pairs(state.cast_threats) do
			if ct.unit and Entity.IsAlive(ct.unit) then
				local eta = ct.hit_at - now
				if eta >= -0.025 and eta <= 0.65 then
					hits[#hits + 1] = { eta = math.max(0, eta), dmg = ct.dmg, src = "cast", is_stun = ct.is_stun == true }
				end
			end
		end
		local seen_sw = {}
		local tick_dt = (GlobalVars and GlobalVars.GetIntervalPerTick and GlobalVars.GetIntervalPerTick()) or 0.0333
		local just_took_hit = (now - (state.last_hit_at or -99)) <= math.max(0.085, tick_dt * 2.5)
		local obs_floor = ((now - (state.obs_hit_at or -99)) <= 3.5 and (state.obs_hit_b or 0) > 0)
			and math.min(state.obs_hit_a or 0, state.obs_hit_b or 0) or 0
		for idx, sw in pairs(state.enemy_swings) do
			if sw.unit and Entity.IsAlive(sw.unit) then
				local eta = sw.hit_at - now
				local stale_anim = just_took_hit and ((sw.start_at or 0) < ((state.last_hit_at or 0) - 0.05))
				local still_atk = (not stale_anim) and NPC.IsAttacking and NPC.IsAttacking(sw.unit)
				local sw_dmg_eff = math.max(sw.dmg or state.max_close_hit, obs_floor)
				if eta >= -0.025 and eta <= 0.65 then
					seen_sw[idx] = true
					hits[#hits + 1] = { eta = math.max(0.01, eta), dmg = sw_dmg_eff, src = "swing" }
				elseif still_atk and eta < -0.025 and eta >= -0.18 then
					-- Windup underestimated turn/backswing: keep swing guarded until impact or animation end!
					seen_sw[idx] = true
					hits[#hits + 1] = { eta = 0.055, dmg = sw_dmg_eff, src = "swing" }
				end
			end
		end
		-- Active melee windup & rhythm prediction when OnUnitAnimation missed or flickered between backswing and next attack
		for i = 1, #state.enemy_close do
			local ce = state.enemy_close[i]
			if ce and not seen_sw[ce.idx] and ce.unit and Entity.IsAlive(ce.unit) then
				if (not ce.is_ranged) and ce.dmg > 12 then
					local rhy = state.enemy_rhythm[ce.idx]
					local sw = state.enemy_swings[ce.idx]
					local stale_anim = just_took_hit and ((not sw) or ((sw.start_at or 0) < ((state.last_hit_at or 0) - 0.05)))
					local eff_attacking = (not stale_anim) and NPC.IsAttacking(ce.unit)
					local period = 1.0 / math.max(0.25, ce.aps)
					local base_pt = (rhy and rhy.atk_pt and rhy.atk_pt > 0.06) and rhy.atk_pt or H.clamp(0.45 / math.max(0.4, ce.aps), 0.14, 0.34)
					local est_pt = nil
					if eff_attacking then
						est_pt = base_pt
						if rhy and rhy.next_hit_at then
							local r_eta = rhy.next_hit_at - now
							if r_eta > base_pt and r_eta <= math.min(0.48, period * 0.92) then
								est_pt = r_eta
							end
						end
					elseif rhy and rhy.next_hit_at and (ce.attacking or ((now - (rhy.last_landed_at or -99)) <= (period + 0.20))) then
						local r_eta = rhy.next_hit_at - now
						if r_eta >= 0.015 and r_eta <= math.min(0.65, period + 0.05) then
							est_pt = r_eta
						end
					end
					if est_pt then
						hits[#hits + 1] = { eta = est_pt, dmg = math.max(ce.dmg, obs_floor), src = "atk", speculative = true }
					end
				end
			end
		end
	end

	if ui.dot_sync:Get() and state.dot_active then
		local dot_added = false
		local mag_m = H.magic_mult(me)
		local per_dmg = math.max(16 * mag_m, state.last_dot_tick_dmg, state.dot_dps * math.max(0.20, state.dot_fastest_iv) / math.max(1, state.dot_count))
		if state.last_dot_tick_at > 0 then
			local iv = math.min(state.dot_fastest_iv, state.dot_measured_iv)
			if iv >= 0.15 then
				local until_next = iv - (now - state.last_dot_tick_at)
				if until_next >= -0.015 and until_next <= 0.22 then
					hits[#hits + 1] = { eta = math.max(0, until_next), dmg = math.max(per_dmg, state.dot_dps * iv), src = "dot" }
					dot_added = true
				end
			end
		end
		if not dot_added and state.dot_timers then
			for _, dt_info in pairs(state.dot_timers) do
				local iv = dt_info.iv or 1.0
				local elapsed = math.max(0, now - (dt_info.anchor or now))
				local rem = iv - (elapsed % iv)
				if rem <= 0.22 then
					hits[#hits + 1] = { eta = math.max(0, rem), dmg = per_dmg, src = "dot" }
				end
			end
		end
	end

	table.sort(hits, function(a, b) return a.eta < b.eta end)
	return hits
end

function H.eval_toggle_safety(hp, hits)
	local ping_out = H.ping_out()
	local ping_in = H.ping_in()
	local rtt = ping_out + ping_in
	local fdt = H.frame_dt()
	local tick_dt = (GlobalVars and GlobalVars.GetIntervalPerTick and GlobalVars.GetIntervalPerTick()) or 0.0333
	local pipe_gap = ui.pipeline:Get() and math.max(K.TICK_SEC, tick_dt * 2 + 0.002) or (rtt + fdt)
	local t_off_srv = ping_out
	local t_on_srv = ping_out + pipe_gap + tick_dt * 0.5 + 0.045
	local bonus_hp = state.armlet_bonus_hp or 550
	local hp_off = math.max(1, hp - bonus_hp)
	local true_lethal_floor = 25
	local safe_tank_floor = 35

	local die_in_1hp_gap = false
	local die_during_ramp = false
	local cum_toggle_dmg = 0
	local soon_stay_dmg = 0
	local all_06s_dmg = 0
	local soonest_srv = math.huge
	local soonest_dmg = 0
	local can_pre_stun = false
	-- Dynamically calculate exact ramp horizon needed for current enemy burst (+550/+660 HP over 0.60s)
	local ref_hit = math.max(180, state.max_close_hit or 220)
	local dyn_ramp_need = ((ref_hit + true_lethal_floor) / bonus_hp) * 0.60 + tick_dt
	local ramp_check_win = t_on_srv + H.clamp(dyn_ramp_need, 0.24, 0.50)

	for i = 1, #hits do
		local h = hits[i]
		-- Confirmed hits drive EMERG_SYNC; fallback active melee windups ("atk") also guard die_in_1hp_gap & hold_for_hit!
		local confirmed = not h.speculative
		local melee_guard = confirmed or (h.src == "atk")
		local eta_srv = math.max(0, h.eta - ping_in)
		if melee_guard and eta_srv < soonest_srv then
			soonest_srv = eta_srv
			soonest_dmg = h.dmg
		end
		-- Symmetric lookahead: compare staying vs toggling over exact same imminent confirmed window!
		if confirmed and eta_srv <= ramp_check_win then
			soon_stay_dmg = soon_stay_dmg + h.dmg
		end
		if eta_srv <= 0.62 then
			all_06s_dmg = all_06s_dmg + h.dmg
		end
		if confirmed and h.is_stun and eta_srv > (t_on_srv + 0.04) and eta_srv <= 0.45 and hp <= 340 then
			can_pre_stun = true
		end
		if melee_guard and eta_srv >= 0 then
			if eta_srv <= (t_on_srv + fdt * 0.75) then
				cum_toggle_dmg = cum_toggle_dmg + h.dmg
				if (hp_off - cum_toggle_dmg) <= 2 then
					die_in_1hp_gap = true
				end
			elseif eta_srv <= ramp_check_win then
				cum_toggle_dmg = cum_toggle_dmg + h.dmg
				local dt_r = math.max(0, eta_srv - t_on_srv)
				local ramp_hp = hp_off + math.min(bonus_hp, (dt_r / 0.60) * bonus_hp) - 45 * dt_r - cum_toggle_dmg
				if ramp_hp <= true_lethal_floor then
					die_during_ramp = true
				end
			end
		end
	end

	-- Hold whenever toggling now would die at 1 HP OR mid-ramp while staying survives (or survives better than toggling!)
	local hold_stay_dmg = math.max(soon_stay_dmg, (soonest_dmg > 0 and soonest_srv <= ramp_check_win) and soonest_dmg or 0)
	local drain_pad = 45 * math.min(0.55, soonest_srv < 900 and soonest_srv or 0)
	local stay_hp_safe = (hp - hold_stay_dmg) > safe_tank_floor
	local stay_kills_soon = soon_stay_dmg > 0 and (hp - soon_stay_dmg) <= true_lethal_floor
	local hp_if_stay = hp - drain_pad - hold_stay_dmg
	local hp_if_tog = bonus_hp
	if soonest_srv < 900 then
		if soonest_srv <= (t_on_srv + fdt * 0.75) then
			hp_if_tog = hp_off - hold_stay_dmg
		else
			local dt_r = math.max(0, soonest_srv - t_on_srv)
			hp_if_tog = hp_off + math.min(bonus_hp, (dt_r / 0.60) * bonus_hp) - 45 * dt_r - hold_stay_dmg
		end
	end
	local toggle_worse = (die_in_1hp_gap or die_during_ramp) and (hp_if_stay > (hp_if_tog + 12)) and (hp_if_stay > 8)
	local hold_for_hit = (soonest_srv <= ramp_check_win) and (die_in_1hp_gap or die_during_ramp) and (stay_hp_safe or toggle_worse)
	if die_in_1hp_gap or die_during_ramp then
		can_pre_stun = false
	end

	return {
		die_in_1hp_gap = die_in_1hp_gap,
		die_during_ramp = die_during_ramp,
		hold_for_hit = hold_for_hit,
		stay_kills_soon = stay_kills_soon,
		stay_kills_cycle = (hp - all_06s_dmg) <= safe_tank_floor,
		can_pre_stun = can_pre_stun,
		soon_stay_dmg = soon_stay_dmg,
		all_06s_dmg = all_06s_dmg,
		soonest_srv = soonest_srv,
		soonest_dmg = soonest_dmg,
		t_on_srv = t_on_srv,
		hp_if_stay = hp_if_stay,
		hp_if_tog = hp_if_tog,
	}
end

function H.is_safe_toggle_window(hp, now, any_proj, proj_eta, proj_dmg, melee_dmg)
	local fdt = H.frame_dt()
	local gap_pad = (ui.pipeline:Get() and K.TICK_SEC or H.rtt()) + fdt
	-- Wait briefly for a survivable ranged projectile landing right inside our toggle window
	if ui.proj_sync:Get() and any_proj and (melee_dmg or 0) <= 0 and proj_eta > 0.00 and proj_eta <= gap_pad and proj_dmg > 20 then
		if (hp - proj_dmg) > math.max(110, state.max_close_hit + 50) then
			return false
		end
	end
	-- Sync with ALL active DoTs (even multiple DoTs or in melee!): wait <=55ms for an imminent survivable DoT tick
	if ui.dot_sync:Get() and state.dot_active and not any_proj then
		local dot_win = math.min(0.055, gap_pad)
		local tick_est = math.max(18, state.last_dot_tick_dmg, state.dot_dps * math.max(0.20, state.dot_fastest_iv))
		if (hp - tick_est) > 45 then
			if state.last_dot_tick_at > 0 then
				local iv = math.min(state.dot_fastest_iv, state.dot_measured_iv)
				if iv >= 0.45 then
					local since_tick = now - state.last_dot_tick_at
					local until_next = iv - since_tick
					if since_tick > 0.12 and until_next > 0.00 and until_next <= dot_win then
						return false
					end
				end
			end
			if state.dot_timers then
				for _, dt_info in pairs(state.dot_timers) do
					local iv = dt_info.iv or 1.0
					if iv >= 0.45 then
						local rem = iv - (math.max(0, now - (dt_info.anchor or now)) % iv)
						if rem > 0.00 and rem <= dot_win then
							return false
						end
					end
				end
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
	local rtt = H.rtt()

	-- 0. Finish any active pipelined OFF->ON / watchdog transition first!
	if H.tick_toggle_fsm(me, armlet, is_on, now) then
		return
	end

	-- 1. Track live DoTs, HP drops, projectiles, casts & 1v1-5v1 threats
	H.update_dots_and_hp(me, now, is_on)
	local any_proj, proj_eta, proj_dmg, total_soon_dmg = H.update_projectiles_and_casts(me, now)
	local enemy_near, melee_dmg, melee_eta, safe_for_off = H.scan_threats(me, now, any_proj or hp <= (state.dyn_thr + 300))
	local is_auto = ui.auto_thr:Get()
	local thr = is_auto and math.min(state.dyn_thr, 500) or H.clamp(ui.hp_thr:Get() or 280, 100, 500)
	local p_thr = is_auto and state.protect_thr or thr
	if not is_auto then
		state.dyn_thr = thr
		state.protect_thr = thr
	end
	local in_danger = enemy_near or any_proj or state.dot_active or ((now - state.last_damage_at) <= 2.6)
	-- Active toggle cycling ONLY when real threat exists (no idle spamming 2s after escaping fight!)
	local in_abuse_threat = enemy_near or any_proj or state.dot_active or ((now - state.last_damage_at) <= 0.50)
	state.last_in_danger = in_danger
	state.last_any_proj = any_proj

	local hits = H.collect_imminent_hits(me, now)
	local sim = H.eval_toggle_safety(hp, hits)
	local threat_dmg = math.max(total_soon_dmg, sim.soon_stay_dmg, melee_dmg)

	-- 1.5 Blade Mail / Spiked Carapace attack cancel protection when abusing
	if ui.cancel_attack_bm:Get() and (NPC.IsAttacking(me) or (state.want_atk_target and now < state.want_atk_until)) then
		local atk_r = (NPC.GetAttackRange(me) or 150) + (NPC.GetAttackRangeBonus(me) or 0) + 180
		local bm = H.find_blademail_target(me, atk_r)
		if bm then
			local my_raw = (NPC.GetTrueMaximumDamage and NPC.GetTrueMaximumDamage(me)) or 110
			local reflect_est = my_raw * H.armor_mult(me) * 0.85
			if hp <= math.max(thr + 140, 580) or (hp - reflect_est) <= math.max(110, thr) or (is_on and cd > 0.01) then
				state.want_atk_target = nil
				H.issue_stop_attack(me, now)
				H.dbg("Cancel Attack: Enemy Blade Mail active! HP=" .. tostring(hp))
			end
		end
	end

	-- 2. Power Treads STR Rescue + Shield & Heal Bridging!
	local clk_now = os.clock()
	H.try_treads_str_rescue(me, now, hp, in_danger)
	local force_emg = is_on and (cd > 0.015 or now < state.ramp_until or clk_now < (state.recover_until_clk or 0)) and (hp <= math.max(260, thr * 0.65))
	H.try_abuse_shield(me, now, hp, p_thr, in_danger, threat_dmg, cd, force_emg)
	H.try_abuse_heal(me, now, hp, p_thr, in_danger, threat_dmg, cd, force_emg)

	-- Re-read HP after instant self-heal/shield/treads
	hp = Entity.GetHealth(me) or hp

	-- 3. Fearless 1-Tick Pipelined Armlet Execution (never stalls in melee!)
	local fdt = H.frame_dt()
	local lead = (ui.pipeline:Get() and (0.14 + rtt * 0.5 + fdt * 1.5) or (0.14 + rtt + fdt * 1.5)) + H.ping_in()
	local fatal_floor = math.max(45, state.axe_dunk_floor)
	local on_echo_lock = (clk_now - (state.toggle_on_clk or 0)) < math.max(0.15, rtt + 0.10)
	local auto_off_lock = (clk_now - (state.auto_off_clk or 0)) < 0.45
	local just_hit = (now - state.last_hit_at) <= 0.065
	local toggle_thr = math.min(thr, 500)
	local post_cap = is_auto and 500 or toggle_thr
	local post_hit_thr = is_auto and math.min(math.max(toggle_thr, state.max_close_hit + 65), post_cap, 500) or toggle_thr
	local real_hit = (state.last_hit_dmg or 0) >= math.max(25, (state.max_close_hit or 80) * 0.40)
	local rec_done = clk_now >= (state.recover_until_clk or 0)
	local post_hit_break_rec = just_hit and real_hit
		and ((state.last_hit_at or 0) > ((state.toggle_on_at or 0) + rtt + 0.05))
		and ((clk_now - (state.toggle_on_clk or 0)) >= 0.14)
		and (hp <= post_hit_thr)
	if not is_on then
		if (not on_echo_lock) and ui.proj_sync:Get() and any_proj and total_soon_dmg > 0 then
			if proj_eta <= (lead + 0.28) and (hp - total_soon_dmg) <= p_thr then
				if H.start_abuse_toggle(me, armlet, false, now, "PROJ_ON") then return end
			end
		end
		if (not on_echo_lock) and (not auto_off_lock) and in_abuse_threat and hp <= p_thr and H.start_abuse_toggle(me, armlet, false, now, "LOW_HP_ON") then
			return
		end
	elseif in_abuse_threat and cd <= 0.005 and (rec_done or post_hit_break_rec) then
		local bonus_hp = state.armlet_bonus_hp or 550
		-- Emergency toggle ONLY if confirmed hit kills staying AND our OFF->RE-ON clears before impact!
		if rec_done and sim.stay_kills_soon and (not sim.die_in_1hp_gap) and ((sim.hp_if_tog or 0) > (sim.hp_if_stay or 0)) and hp < (bonus_hp - 10) then
			if H.start_abuse_toggle(me, armlet, true, now, "EMERG_SYNC") then return end
		end
		-- Lethal projectile / cast incoming
		if rec_done and ui.proj_sync:Get() and any_proj and total_soon_dmg > 0 and hp < (bonus_hp - 10) then
			if (hp - total_soon_dmg) <= fatal_floor and proj_eta >= 0.045 and proj_eta <= (lead + 0.35) then
				if H.start_abuse_toggle(me, armlet, true, now, "LETHAL_PROJ") then return end
			end
		end
		-- Pre-toggle right before incoming stun lands
		if rec_done and sim.can_pre_stun then
			if H.start_abuse_toggle(me, armlet, true, now, "PRE_STUN") then return end
		end
		-- Hold when toggling would die at 1 HP or mid-ramp while staying survives; allow ONLY fresh POST_HIT (<=0.065s) right after impact!
		if not sim.hold_for_hit then
			local safe_win = H.is_safe_toggle_window(hp, now, any_proj, proj_eta, proj_dmg, melee_dmg)
			-- When HP easily survives one clean melee hit and melee enemies are swinging, prefer waiting to POST_HIT after their hit!
			-- Do NOT force blind pre-hit drops into enemy melee swings just because passive Axe ult exists unless enemy isn't actively swinging.
			local axe_cast_active = false
			for _, ct in pairs(state.cast_threats) do
				if ct and ct.name == "axe_culling_blade" then
					axe_cast_active = true
					break
				end
			end
			local safe_tank_floor = math.max(state.max_close_hit + 55, 290)
			local wait_melee_tank = (melee_dmg or 0) > 0 and hp > safe_tank_floor and (not axe_cast_active)
			local skip_downgrade = (sim.soonest_srv or 999) < 0.65 and (sim.hp_if_stay or 0) > 20 and (sim.hp_if_tog or 0) < (hp - 10)
			if just_hit and hp <= post_hit_thr and safe_win and (rec_done or post_hit_break_rec) then
				if H.start_abuse_toggle(me, armlet, true, now, "POST_HIT", post_hit_break_rec) then return end
			elseif rec_done and hp <= toggle_thr and (not wait_melee_tank) and (not skip_downgrade) then
				if safe_win then
					if H.start_abuse_toggle(me, armlet, true, now, "THR_" .. tostring(toggle_thr)) then return end
				else
					H.dbg_gate("safe_win", string.format("is_safe_toggle_window=false HP=%d proj_eta=%.3f", hp, proj_eta or 99))
				end
			end
		elseif hp <= math.min(thr, 500) then
			H.dbg_gate("hold_hit", string.format("hold_for_hit HP=%d soonest=%.3fs dmg=%d", hp, sim.soonest_srv or 0, math.floor(sim.soonest_dmg or 0)))
		end
	elseif in_abuse_threat and hp <= math.min(thr, 500) and cd > 0.005 then
		H.dbg_gate("cd_lowhp", string.format("in_danger HP=%d <= thr=%d waiting cd=%.3fs", hp, math.min(thr, 500), cd))
	end

	-- 5. Smart Combat Auto-ON (attack orders, attack animations & live swinging at Heroes / Roshan / Towers)
	if (ui.auto_on_atk:Get() or ui.auto_on_obj:Get()) and H.can_auto_on_now(me, armlet, clk_now) then
		local want_on = false
		local atk_r = (NPC.GetAttackRange(me) or 150) + (NPC.GetAttackRangeBonus(me) or 0) + 170
		local mp = Entity.GetAbsOrigin(me)
		if state.want_atk_target and now < state.want_atk_until and H.is_attack_target_eligible(me, state.want_atk_target) then
			local tp = Entity.GetAbsOrigin(state.want_atk_target)
			if tp and mp and H.dist2d(mp, tp) <= (atk_r + 120) then
				want_on = true
			end
		end
		if (not want_on) and (NPC.IsAttacking(me) or (state.want_atk_until > now)) and mp then
			if ui.auto_on_atk:Get() then
				local near_h = Heroes.InRadius(mp, atk_r, Entity.GetTeamNum(me), Enum.TeamType.TEAM_ENEMY)
				if near_h then
					for i = 1, #near_h do
						local h = near_h[i]
						if h and Entity.IsAlive(h) and not Entity.IsDormant(h) and H.is_facing_pos(me, Entity.GetAbsOrigin(h), 0.25) then
							want_on = true
							break
						end
					end
				end
			end
			if (not want_on) and ui.auto_on_obj:Get() and NPCs and type(NPCs.InRadius) == "function" then
				local near_n = NPCs.InRadius(mp, atk_r + 40, Entity.GetTeamNum(me), Enum.TeamType.TEAM_ENEMY)
				if near_n then
					for i = 1, #near_n do
						local n = near_n[i]
						if n and Entity.IsAlive(n) and (NPC.IsTower(n) or NPC.IsBarracks(n) or (NPC.IsRoshan and NPC.IsRoshan(n)) or Entity.GetClassName(n) == "C_DOTA_BaseNPC_Fort")
							and H.is_facing_pos(me, Entity.GetAbsOrigin(n), 0.25) then
							want_on = true
							break
						end
					end
				end
			end
		end
		if want_on and H.can_auto_on_now(me, armlet, clk_now) then
			if H.send_armlet_toggle(me, armlet) then
				state.toggle_fsm = "auto_on_wait"
				state.toggle_on_at = now
				state.toggle_on_clk = clk_now
				state.watchdog_until = now + ping + 0.28
				state.watchdog_until_clk = clk_now + ping + 0.28
				state.last_order_at = now
				state.last_order_clk = clk_now
				state.last_combat_at = now
				state.ramp_until = now + K.RAMP_TIME + 0.04
				H.dbg("Auto-ON: Combat target")
				return
			end
		end
	end

	-- 6. Smart Auto-OFF when safely out of combat (never kills you, never turns off under AA Ice Blast / DoTs / projectiles!)
	if is_on and state.toggle_fsm == nil and ui.auto_off_safe:Get() and safe_for_off and (not any_proj) and (not state.dot_active) and (not state.ice_blast_active) then
		local delay = ui.auto_off_delay:Get() or 3
		local max_pct = ui.auto_off_hp:Get() or 85
		local cur_pct = (hp / math.max(1, max_hp)) * 100
		local safe_hp_floor = math.min(thr, 300) + 35
		local post_off_hp = hp - (state.armlet_bonus_hp or 550)
		if (not NPC.IsAttacking(me)) and (not state.want_atk_target or now >= state.want_atk_until)
			and (now - state.last_combat_at) >= delay and (now - state.last_damage_at) >= delay
			and cur_pct <= max_pct and hp > safe_hp_floor and post_off_hp > 150 and cd <= 0.01 and now >= state.ramp_until and (clk_now - state.last_order_clk) >= (ping + 0.35) then
			if H.can_toggle_now(me, armlet) then
				if H.send_armlet_toggle(me, armlet) then
					state.auto_off_at = now
					state.auto_off_clk = clk_now
					state.last_order_at = now
					state.last_order_clk = clk_now
					H.dbg("Auto-OFF: Safe out of combat")
					return
				end
			end
		end
	end
end

-- ============================================================================
-- Fonts & Theme Helpers (matched to Puck Pro / Invoker Pro)
-- ============================================================================
function R.ensure_fonts()
	if R.fonts_loaded then return end
	R.font_n = Render.LoadFont("Inter", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.NORMAL)
	R.font_b = Render.LoadFont("Inter", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.BOLD)
	R.font_panel = Render.LoadFont("MuseoSansEx", Enum.FontCreate.FONTFLAG_ANTIALIAS, 500)
	if not R.font_n or R.font_n == 0 then
		R.font_n = R.font_b
	end
	if not R.font_panel or R.font_panel == 0 then
		R.font_panel = R.font_b
	end
	R.font_icon = Render.LoadFont("FontAwesome", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.NORMAL)
	if not R.font_icon or R.font_icon == 0 then
		R.font_icon = R.font_b
	end
	R.f_bold = R.font_b
	R.f_reg = R.font_n
	R.f_small = R.font_n
	if Render.LoadImage then
		R.armlet_img = Render.LoadImage(K.ICON_ARMLET)
	end
	R.fonts_loaded = true
end

function R.get_theme()
	local clk = os.clock()
	if not R.theme or clk >= R.theme_at then
		local s = (Menu and type(Menu.Style) == "function" and Menu.Style()) or {}
		R.theme = {
			bg = s.main_background or Color(15, 18, 26, 232),
			card = s.group_background or Color(22, 26, 36, 218),
			btn_bg = s.button_background or Color(34, 40, 56, 220),
			outline = s.outline or Color(255, 255, 255, 36),
			primary = s.primary or Color(255, 95, 85, 255),
			text = s.active_widgets_text or Color(242, 246, 252, 255),
			subtext = s.primary_widgets_text or Color(168, 178, 196, 230),
			active = s.indication_active or Color(98, 228, 148, 240),
		}
		R.theme_at = clk + 0.25
	end
	return R.theme
end

-- ============================================================================
-- GitHub Auto-Updater (ro33-it/armlet-pro) & In-Game Update Card
-- ============================================================================
function H.upd_parse_ver(s)
	local t = tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")
	local a, b, c = t:match("^v?(%d+)%.(%d+)%.(%d+)$")
	if not a then return nil end
	return { tonumber(a), tonumber(b), tonumber(c) }
end

function H.upd_ver_cmp(va, vb)
	if not va or not vb then return nil end
	for i = 1, 3 do
		if va[i] < vb[i] then return -1 end
		if va[i] > vb[i] then return 1 end
	end
	return 0
end

function H.upd_read_file(path)
	if not path or not io or type(io.open) ~= "function" then return nil end
	local f = io.open(path, "rb")
	if not f then return nil end
	local data = f:read("*a")
	f:close()
	return data
end

function H.upd_write_file(path, content)
	if not path or type(content) ~= "string" or not io or type(io.open) ~= "function" then
		return false
	end
	local orig = H.upd_read_file(path)
	local bak = path .. ".backup"
	local tmp = path .. ".tmp"
	local bak_ok = false
	if orig and #orig > 0 then
		local fb = io.open(bak, "wb")
		if fb then
			local ok_bw = fb:write(orig)
			local ok_bf = fb:flush()
			local ok_bc = fb:close()
			if ok_bw and ok_bf ~= false and ok_bc ~= false and H.upd_read_file(bak) == orig then
				bak_ok = true
			end
		end
	end
	local has_rm = os and type(os.remove) == "function"
	local has_rn = os and type(os.rename) == "function"
	local ft = io.open(tmp, "wb")
	if ft then
		local ok_tw = ft:write(content)
		local ok_tf = ft:flush()
		local ok_tc = ft:close()
		local verify = H.upd_read_file(tmp)
		if ok_tw and ok_tf ~= false and ok_tc ~= false and verify == content then
			if has_rm and has_rn then
				local ok_ren = os.rename(tmp, path)
				if not ok_ren then
					os.remove(path)
					ok_ren = os.rename(tmp, path)
				end
				if ok_ren and H.upd_read_file(path) == content then
					return true
				end
			end
		end
		if has_rm then os.remove(tmp) end
	end
	local fw = io.open(path, "wb")
	if fw then
		local ok_fw = fw:write(content)
		local ok_ff = fw:flush()
		local ok_fc = fw:close()
		if ok_fw and ok_ff ~= false and ok_fc ~= false and H.upd_read_file(path) == content then
			return true
		end
	end
	if orig and #orig > 0 and H.upd_read_file(path) ~= orig then
		local restored = false
		if bak_ok and has_rn then
			restored = os.rename(bak, path) == true and H.upd_read_file(path) == orig
		end
		if not restored then
			local fr = io.open(path, "wb")
			if fr then
				fr:write(orig)
				fr:flush()
				fr:close()
			end
		end
	end
	return false
end

function H.upd_log(msg)
	if Log and type(Log.Write) == "function" then
		Log.Write("[Armlet Pro] " .. tostring(msg))
	end
end

function H.upd_validate_script(body, target_ver)
	if type(body) ~= "string" or #body < K.UPD_MIN_BYTES then
		H.upd_log("Update validate failed: size=" .. tostring(type(body) == "string" and #body or 0))
		return false
	end
	if body:sub(1, 3) == "\239\187\191" then body = body:sub(4) end
	if body:find("^%s*<") then
		H.upd_log("Update validate failed: HTML response")
		return false
	end
	local rv = body:match('^%s*VERSION%s*=%s*"([^"]+)"') or body:match('\r?\n%s*VERSION%s*=%s*"([^"]+)"')
	local rv_t = H.upd_parse_ver(rv)
	local tv_t = H.upd_parse_ver(target_ver)
	if not rv_t or not tv_t or H.upd_ver_cmp(rv_t, tv_t) < 0 then
		H.upd_log("Update validate failed: expected >= " .. tostring(target_ver) .. ", got " .. tostring(rv))
		return false
	end
	if not body:find("return%s+script%s*$") then
		H.upd_log("Update validate failed: missing 'return script' at EOF")
		return false
	end
	if type(load) == "function" then
		local ok_p, chunk, lerr = pcall(load, body, "armlet_pro_upd", "t")
		if not ok_p or not chunk then
			H.upd_log("Update validate failed: Lua syntax error: " .. tostring(lerr or chunk))
			return false
		end
	end
	return true
end

function H.upd_kv_get(key, def)
	if type(db) == "userdata" or type(db) == "table" then
		local v = db[K.DB_KEY .. "_" .. key]
		if v ~= nil and v ~= "" then return v end
	end
	if Config and type(Config.ReadString) == "function" then
		local cv = Config.ReadString(K.DB_KEY, key, "")
		if cv ~= nil and cv ~= "" then return cv end
	end
	return def
end

function H.upd_kv_set(key, val)
	if type(db) == "userdata" or type(db) == "table" then
		if val == nil or val == "" then
			db[K.DB_KEY .. "_" .. key] = nil
		else
			db[K.DB_KEY .. "_" .. key] = val
		end
	end
	if Config and type(Config.WriteString) == "function" then
		Config.WriteString(K.DB_KEY, key, val == nil and "" or tostring(val))
	end
end

function H.upd_can_open(path)
	if not path or not io or type(io.open) ~= "function" then return false end
	local f = io.open(path, "rb")
	if not f then return false end
	f:close()
	return true
end

function H.upd_scripts_dir()
	local dir = ""
	if Engine and type(Engine.GetCheatDirectory) == "function" then
		dir = tostring(Engine.GetCheatDirectory() or ""):gsub("\\", "/"):gsub("/+$", "")
	end
	if dir ~= "" and (H.upd_can_open(dir .. "/scripts/" .. K.UPD_FILE) or H.upd_can_open(dir .. "/debug.log") or H.upd_can_open(dir .. "/gui.json")) then
		return dir .. "/scripts", dir
	end
	if H.upd_can_open("scripts/" .. K.UPD_FILE) or H.upd_can_open("debug.log") or H.upd_can_open("gui.json") then
		return "scripts", "."
	end
	if dir ~= "" then
		return dir .. "/scripts", dir
	end
	return nil, nil
end

function H.upd_is_browser_dup_name(fname)
	local low = tostring(fname or ""):lower()
	if low == "" or low == K.UPD_FILE:lower() then return false end
	if low:match("^armlet_pro%s*%(%d+%)") then return true end
	if low:match("^armlet_pro[_%-]%d+%.lua$") then return true end
	if low:match("^armlet_pro%s*%-") then return true end
	return false
end

function H.upd_read_log_scripts(cheat_dir)
	local out = {}
	if not cheat_dir or not io or type(io.open) ~= "function" then return out end
	local log_path = (cheat_dir == "." or cheat_dir == "") and "debug.log" or (cheat_dir .. "/debug.log")
	local f = io.open(log_path, "rb")
	if not f then return out end
	local txt = nil
	if type(f.seek) == "function" then
		local sz = f:seek("end")
		if type(sz) == "number" then
			f:seek("set", math.max(0, sz - 65536))
			txt = f:read(65536)
		end
	end
	if not txt then txt = f:read("*a") end
	f:close()
	if type(txt) ~= "string" or #txt == 0 then return out end
	local last_pos = nil
	local from = 1
	while true do
		local p = txt:find("loaded userscripts:", from, true)
		if not p then break end
		last_pos = p + 19
		from = last_pos
	end
	if not last_pos then return out end
	local chunk = txt:sub(last_pos)
	local started = false
	for raw in chunk:gmatch("([^\r\n]*)[\r\n]?") do
		local line = raw:gsub("^%s+", ""):gsub("%s+$", "")
		if line == "" then
			if started then break end
		else
			local valid = line:find("%.lua$") and (not line:find('[/\\:%*%?"<>|]')) and (not line:find("..", 1, true))
			if not valid then
				if started then break end
			else
				started = true
				out[#out + 1] = line
			end
		end
	end
	return out
end

function H.upd_inspect_file(path, fname)
	if not path or not io or type(io.open) ~= "function" then return nil end
	local f = io.open(path, "rb")
	if not f then return nil end
	local sz, head_txt, tail_txt = nil, nil, nil
	if type(f.seek) == "function" then
		sz = f:seek("end")
		if type(sz) == "number" then
			if sz < K.UPD_MIN_BYTES then
				f:close()
				return nil
			end
			f:seek("set", 0)
			head_txt = f:read(math.min(sz, 393216))
			f:seek("set", math.max(0, sz - 128))
			tail_txt = f:read(128)
		end
	end
	if not head_txt then
		head_txt = f:read("*a")
		tail_txt = head_txt and head_txt:sub(-128) or ""
		sz = head_txt and #head_txt or 0
	end
	f:close()
	if type(head_txt) ~= "string" or #head_txt < K.UPD_MIN_BYTES or type(tail_txt) ~= "string" then return nil end
	if not head_txt:find("arp_grp_core", 1, true) then return nil end
	if not head_txt:find('ITEM_NAME%s*=%s*"item_armlet"') then return nil end
	if not head_txt:find('DB_KEY%s*=%s*"armlet_pro"') then return nil end
	if not tail_txt:find("return%s+script%s*$") then return nil end
	local ver = head_txt:match('\r?\n%s*VERSION%s*=%s*"(v?%d+%.%d+%.%d+)"') or head_txt:match('^%s*VERSION%s*=%s*"(v?%d+%.%d+%.%d+)"')
	local ver_t = H.upd_parse_ver(ver) or { 0, 0, 0 }
	return {
		name = fname,
		path = path,
		size = sz,
		ver = ver or "v0.0.0",
		ver_t = ver_t,
		is_canon = (fname:lower() == K.UPD_FILE:lower()),
	}
end

function H.upd_scan_files(include_log)
	local sdir, cdir = H.upd_scripts_dir()
	if not sdir then return {} end
	local cands = {}
	local seen = {}
	local function add_cand(nm)
		if type(nm) ~= "string" or nm == "" then return end
		local low = nm:lower()
		if not seen[low] then
			seen[low] = true
			cands[#cands + 1] = nm
		end
	end
	if include_log and cdir then
		local logged = H.upd_read_log_scripts(cdir)
		for i = 1, #logged do add_cand(logged[i]) end
	end
	add_cand(K.UPD_FILE)
	for i = 1, 25 do
		add_cand("armlet_pro (" .. tostring(i) .. ").lua")
	end
	for i = 1, 15 do
		add_cand("armlet_pro(" .. tostring(i) .. ").lua")
		add_cand("armlet_pro_" .. tostring(i) .. ".lua")
		add_cand("armlet_pro-" .. tostring(i) .. ".lua")
	end
	add_cand("armlet_pro (1) (1).lua")
	add_cand("armlet_pro (2) (1).lua")
	add_cand("armlet_pro - Copy.lua")
	add_cand("armlet_pro - копия.lua")
	local found = {}
	for i = 1, #cands do
		local nm = cands[i]
		local rec = H.upd_inspect_file(sdir .. "/" .. nm, nm)
		if rec then found[#found + 1] = rec end
	end
	return found
end

function H.upd_consolidate_files()
	local sdir = H.upd_scripts_dir()
	if not sdir then return 0, 0, false end
	local files = H.upd_scan_files(true)
	if #files <= 1 then return 0, 0, false end
	local best, canon, had_old = nil, nil, false
	for i = 1, #files do
		local f = files[i]
		if f.is_canon then canon = f end
		if H.upd_ver_cmp(f.ver_t, K.DUP_GUARD_MIN_VER) < 0 then had_old = true end
		if not best then
			best = f
		else
			local cmp = H.upd_ver_cmp(f.ver_t, best.ver_t)
			if cmp > 0 or (cmp == 0 and f.is_canon and not best.is_canon) then best = f end
		end
	end
	local my_ver_t = H.upd_parse_ver(K.VERSION)
	if not best or (my_ver_t and H.upd_ver_cmp(best.ver_t, my_ver_t) < 0) then
		return 0, #files, false
	end
	local canon_path = sdir .. "/" .. K.UPD_FILE
	local canon_ok = false
	if canon and H.upd_ver_cmp(canon.ver_t, best.ver_t) == 0 then
		local cb = H.upd_read_file(canon.path)
		if cb and H.upd_validate_script(cb, canon.ver) then
			canon_ok = true
			canon_path = canon.path
		end
	end
	if not canon_ok then
		local src_bytes = H.upd_read_file(best.path)
		if src_bytes and H.upd_validate_script(src_bytes, best.ver) then
			if src_bytes:sub(1, 3) == "\239\187\191" then src_bytes = src_bytes:sub(4) end
			if H.upd_write_file(canon_path, src_bytes) and H.upd_read_file(canon_path) == src_bytes then
				canon_ok = true
			end
		end
	end
	if not canon_ok then return 0, #files - 1, false end
	local canon_low = canon_path:lower()
	local removed, locked = 0, 0
	for i = 1, #files do
		local f = files[i]
		if f.path:lower() ~= canon_low and not f.is_canon then
			if os and type(os.remove) == "function" then os.remove(f.path) end
			if H.upd_read_file(f.path) == nil then
				removed = removed + 1
				if Log and type(Log.Write) == "function" then
					Log.Write("[Armlet Pro] Removed duplicate script: " .. f.name .. " (" .. f.ver .. ")")
				end
			else
				locked = locked + 1
				if Log and type(Log.Write) == "function" then
					Log.Write("[Armlet Pro] Failed to remove duplicate script: " .. f.name)
				end
			end
		end
	end
	local need_reload = had_old or (my_ver_t ~= nil and H.upd_ver_cmp(best.ver_t, my_ver_t) > 0)
	return removed, locked, need_reload
end

function H.upd_script_path()
	local sdir = H.upd_scripts_dir()
	if debug and type(debug.getinfo) == "function" then
		local info = debug.getinfo(1, "S")
		local src = info and info.source
		if type(src) == "string" and src:sub(1, 1) == "@" then
			local cand = src:sub(2):gsub("\\", "/")
			local base = cand:match("([^/]+)$")
			if cand ~= "" and cand:find("%.lua$") and base and not H.upd_is_browser_dup_name(base) and H.upd_read_file(cand) ~= nil then
				return cand
			end
		end
	end
	local files = H.upd_scan_files(true)
	if #files == 1 and not H.upd_is_browser_dup_name(files[1].name) then
		return files[1].path
	end
	if sdir then
		return sdir .. "/" .. K.UPD_FILE
	end
	return nil
end

function H.upd_refresh_ui()
	if not ui.upd_status then return end
	local u = state.upd
	local st = u.st
	local cur = K.VERSION
	local lat = u.latest or cur
	local mode = ui.upd_mode and ui.upd_mode:Get() or 0
	local text = cur
	if (u.dup_warn or 0) > 0 then
		text = string.format(L("arp_upd_st_dup"), cur, u.dup_warn)
	elseif u.checked_latest then
		text = string.format(L("arp_upd_st_idle"), cur)
	elseif mode == 2 then
		text = string.format(L("arp_upd_st_off"), cur)
	end
	if st == "checking" then
		text = string.format(L("arp_upd_st_checking"), cur)
	elseif st == "downloading" then
		text = string.format(L("arp_upd_st_downloading"), lat)
	elseif st == "avail" then
		text = string.format(L("arp_upd_st_avail"), lat)
	elseif st == "ready" then
		text = string.format(L("arp_upd_st_ready"), lat)
	elseif st == "err" then
		text = string.format(L("arp_upd_st_err"), cur)
	elseif st == "nowrite" then
		text = string.format(L("arp_upd_st_nowrite"), lat)
	end
	u.last_lang = loc.GetLanguage()
	u.last_mode = mode
	ui.upd_status:ForceLocalization(text)
	ui.upd_status:Name(text)
	if ui.upd_reload then
		ui.upd_reload:Visible(u.pending_reload == true or u.dup_reload_at ~= nil)
	end
end

function H.upd_mirror_url(mirror, ref, file)
	local url = mirror.base .. ref .. "/" .. file
	if mirror.bust and ref == "main" and os and type(os.time) == "function" then
		state.upd.http_seq = (state.upd.http_seq or 0) + 1
		url = url .. "?t=" .. tostring(math.floor(os.time())) .. "_" .. tostring(state.upd.http_seq)
	end
	return url
end

function H.upd_fetch(urls, idx, timeout_sec, validate_fn, on_done, is_stale_fn)
	if is_stale_fn and is_stale_fn() then return end
	if not HTTP or type(HTTP.Request) ~= "function" then
		on_done(false, "no_http")
		return
	end
	local url = urls[idx]
	if not url then
		on_done(false, "no_url")
		return
	end
	local u = state.upd
	u.http_seq = (u.http_seq or 0) + 1
	local tag = "arp_upd_" .. tostring(u.http_seq) .. "_" .. tostring(idx)
	local sent = HTTP.Request("GET", url, { timeout = timeout_sec or 8, headers = { ["User-Agent"] = "Umbrella-ArmletPro" } }, function(res)
		if is_stale_fn and is_stale_fn() then return end
		local body = res and res.response or nil
		local code = res and tonumber(res.code) or 0
		local ok = (code == 200) and type(body) == "string" and #body > 0
		if ok and validate_fn then
			ok = validate_fn(body) == true
		end
		if ok then
			on_done(true, body)
			return
		end
		if idx < #urls then
			H.upd_fetch(urls, idx + 1, timeout_sec, validate_fn, on_done, is_stale_fn)
		else
			local err = res and (res.error_message or tostring(res.code or "err")) or "err"
			H.upd_log("Fetch failed on all mirrors (last code=" .. tostring(code) .. ", err=" .. tostring(err) .. ", url=" .. tostring(url) .. ")")
			on_done(false, err)
		end
	end, tag)
	if sent == false then
		if idx < #urls then
			H.upd_fetch(urls, idx + 1, timeout_sec, validate_fn, on_done, is_stale_fn)
		else
			on_done(false, "send_fail")
		end
	end
end

function H.upd_parse_changelog_all(body)
	if type(body) ~= "string" or #body == 0 then return nil end
	if body:sub(1, 3) == "\239\187\191" then body = body:sub(4) end
	local sections = {}
	local cur_sec = nil
	local cur_lang = nil
	local function ensure_sec(ver_str)
		local s = { ver = ver_str or K.VERSION, ru = {}, en = {} }
		sections[#sections + 1] = s
		cur_sec = s
		cur_lang = nil
	end
	for raw in body:gmatch("[^\r\n]+") do
		local line = raw:gsub("^%s+", ""):gsub("%s+$", "")
		local hdr = line:match("^%[(.-)%]$")
		if hdr then
			local hv = H.upd_parse_ver(hdr)
			local vlabel = hv and string.format("v%d.%d.%d", hv[1], hv[2], hv[3]) or hdr
			ensure_sec(vlabel)
		elseif line ~= "" then
			local low = line:lower()
			if low == "ru:" then
				if not cur_sec then ensure_sec(K.VERSION) end
				cur_lang = "ru"
			elseif low == "en:" then
				if not cur_sec then ensure_sec(K.VERSION) end
				cur_lang = "en"
			elseif line:sub(1, 1) == "-" or line:sub(1, 1) == "*" then
				if not cur_sec then ensure_sec(K.VERSION) end
				local item = line:sub(2):gsub("^%s+", ""):gsub("%s+$", "")
				if item ~= "" then
					local dst = (cur_lang == "en") and cur_sec.en or cur_sec.ru
					if #dst < 20 then dst[#dst + 1] = item end
				end
			end
		end
	end
	local out = {}
	for i = 1, #sections do
		local s = sections[i]
		if #s.ru > 0 or #s.en > 0 then
			if #s.ru == 0 then s.ru = s.en end
			if #s.en == 0 then s.en = s.ru end
			out[#out + 1] = s
		end
	end
	if #out == 0 then return nil end
	return out
end

function H.upd_parse_changelog(body, target_ver)
	local all = H.upd_parse_changelog_all(body)
	if not all then return nil end
	local tgt_v = H.upd_parse_ver(target_ver)
	if tgt_v then
		for i = 1, #all do
			local hv = H.upd_parse_ver(all[i].ver)
			if hv and H.upd_ver_cmp(hv, tgt_v) == 0 then
				return { ru = all[i].ru, en = all[i].en }
			end
		end
	end
	return { ru = all[1].ru, en = all[1].en }
end

function H.upd_resolve_head_ref(on_done, is_stale_fn)
	local api_url = K.UPD_HEAD_API
	if not api_url or api_url == "" then
		on_done("main")
		return
	end
	H.upd_fetch({ api_url }, 1, 5, function(body)
		local sha = type(body) == "string" and body:match('"sha"%s*:%s*"([0-9a-fA-F]+)"') or nil
		return sha ~= nil and #sha == 40
	end, function(ok, body)
		if is_stale_fn and is_stale_fn() then return end
		local sha = ok and type(body) == "string" and body:match('"sha"%s*:%s*"([0-9a-fA-F]+)"') or nil
		if sha and #sha == 40 then
			state.upd.head_sha = sha
			on_done(sha)
		else
			on_done("main")
		end
	end, is_stale_fn)
end

function H.upd_fetch_changelog(target_ver, on_done, pref_ref)
	local function do_fetch(ref)
		local urls = {}
		if ref and ref ~= "" and ref ~= "main" then
			for _, m in ipairs(K.UPD_MIRRORS) do
				urls[#urls + 1] = H.upd_mirror_url(m, ref, "changelog.txt")
			end
		end
		for _, m in ipairs(K.UPD_MIRRORS) do
			urls[#urls + 1] = H.upd_mirror_url(m, "main", "changelog.txt")
		end
		if target_ver and target_ver ~= "" and target_ver ~= "main" and target_ver ~= ref then
			for _, m in ipairs(K.UPD_MIRRORS) do
				urls[#urls + 1] = H.upd_mirror_url(m, target_ver, "changelog.txt")
			end
		end
		H.upd_fetch(urls, 1, 6, function(body)
			return type(body) == "string" and #body > 0 and not body:find("^%s*<")
		end, function(ok, body)
			if ok then
				local hist = H.upd_parse_changelog_all(body)
				if hist then
					state.upd.remote_history = hist
					state.upd.layout_cache = nil
				end
				if on_done then on_done(H.upd_parse_changelog(body, target_ver), hist) end
			else
				if on_done then on_done(nil, nil) end
			end
		end)
	end
	if pref_ref then
		do_fetch(pref_ref)
	else
		H.upd_resolve_head_ref(do_fetch)
	end
end

function H.upd_fetch_remote_history(on_done, pref_ref)
	H.upd_fetch_changelog(nil, function(_, hist)
		if on_done then on_done(hist) end
	end, pref_ref)
end

function H.upd_open_card(mode)
	local u = state.upd
	u.card_open = true
	u.card_mode = mode or "whatsnew"
	u.card_opened_at = os.clock()
	u.mouse_down = false
	u.scroll = 0
	u.max_scroll = 0
	u.sb_rect = nil
	u.sb_drag = nil
end

function H.upd_wrap_lines(font, fsz, text, max_w)
	local lines = {}
	local cur = ""
	for word in tostring(text or ""):gmatch("%S+") do
		local cand = (cur == "") and word or (cur .. " " .. word)
		if cur ~= "" and Render.TextSize(font, fsz, cand).x > max_w then
			lines[#lines + 1] = cur
			cur = word
		else
			cur = cand
		end
	end
	if cur ~= "" then lines[#lines + 1] = cur end
	if #lines == 0 then lines[1] = "" end
	return lines
end

function H.upd_notes_for_card()
	local u = state.upd
	local is_ru = (loc.GetLanguage() == "ru")
	if u.card_mode == "avail" or u.card_mode == "downloading" or u.card_mode == "ready" then
		if u.remote_notes then
			local list = is_ru and u.remote_notes.ru or u.remote_notes.en
			if list and #list > 0 then return list end
		end
		return { L("arp_upd_card_fallback") }
	end
	local local_list = is_ru and K.CHANGELOG.ru or K.CHANGELOG.en
	if local_list and #local_list > 0 then return local_list end
	return K.CHANGELOG.en or { L("arp_upd_card_fallback") }
end

function H.upd_sections_for_card()
	local u = state.upd
	if u.card_mode == "avail" or u.card_mode == "downloading" or u.card_mode == "ready" then
		return { { ver = tostring(u.latest or K.VERSION), items = H.upd_notes_for_card() } }
	end
	local is_ru = (loc.GetLanguage() == "ru")
	local hist = (type(u.remote_history) == "table" and #u.remote_history > 0) and u.remote_history or K.CHANGELOG_HISTORY
	if type(hist) == "table" and #hist > 0 then
		local out = {}
		for i = 1, #hist do
			local e = hist[i]
			local list = (is_ru and e.ru or e.en) or e.en
			if list and #list > 0 then
				out[#out + 1] = { ver = e.ver, items = list }
			end
		end
		if #out > 0 then return out end
	end
	return { { ver = K.VERSION, items = H.upd_notes_for_card() } }
end

function H.upd_get_layout(text_w)
	local u = state.upd
	local lang = loc.GetLanguage()
	local c = u.layout_cache
	if c
		and c.mode == u.card_mode
		and c.latest == u.latest
		and c.notes == u.remote_notes
		and c.history == u.remote_history
		and c.lang == lang
		and c.text_w == text_w
		and c.font_n == R.font_n
		and c.font_b == R.font_b
	then
		return c
	end
	local sections = H.upd_sections_for_card()
	local multi_ver = (#sections > 1)
	local wrapped_secs = {}
	local y = 0
	for s_i = 1, #sections do
		local sec = sections[s_i]
		local s_items = sec.items or {}
		local sy0 = y
		local v_lbl = tostring(sec.ver or "")
		local vpw = 0
		if multi_ver then
			vpw = Render.TextSize(R.font_b, 11, v_lbl).x + 12
			y = y + 24
		end
		local w_bullets = {}
		for b_i = 1, #s_items do
			local lines = H.upd_wrap_lines(R.font_n, 13, s_items[b_i], text_w)
			local bh = #lines * 17
			local by0 = y
			w_bullets[#w_bullets + 1] = { lines = lines, bh = bh, y0 = by0, y1 = by0 + bh }
			y = y + bh + 6
		end
		if multi_ver and s_i < #sections then y = y + 8 end
		wrapped_secs[#wrapped_secs + 1] = { ver = v_lbl, vpw = vpw, y0 = sy0, y1 = y, bullets = w_bullets }
	end
	c = {
		mode = u.card_mode,
		latest = u.latest,
		notes = u.remote_notes,
		history = u.remote_history,
		lang = lang,
		text_w = text_w,
		font_n = R.font_n,
		font_b = R.font_b,
		multi_ver = multi_ver,
		content_h = y,
		sections = wrapped_secs,
	}
	u.layout_cache = c
	return c
end

function H.upd_install(target_ver, manual)
	local u = state.upd
	if u.st == "downloading" and (os.clock() - (u.busy_since or 0)) <= 125 then return end
	u.req_id = (u.req_id or 0) + 1
	local my_id = u.req_id
	u.st = "downloading"
	u.busy_since = os.clock()
	u.latest = target_ver
	if manual then
		if not u.card_open then
			H.upd_open_card("downloading")
		else
			u.card_mode = "downloading"
		end
	end
	H.upd_refresh_ui()
	local is_stale = function() return u.req_id ~= my_id end
	local function start_download(ref)
		if is_stale() then return end
		local urls = {}
		if ref and ref ~= "" and ref ~= "main" then
			for _, m in ipairs(K.UPD_MIRRORS) do
				urls[#urls + 1] = H.upd_mirror_url(m, ref, K.UPD_FILE)
			end
		end
		for _, m in ipairs(K.UPD_MIRRORS) do
			urls[#urls + 1] = H.upd_mirror_url(m, "main", K.UPD_FILE)
		end
		if target_ver and target_ver ~= "" and target_ver ~= "main" and target_ver ~= ref then
			for _, m in ipairs(K.UPD_MIRRORS) do
				urls[#urls + 1] = H.upd_mirror_url(m, target_ver, K.UPD_FILE)
			end
		end
		H.upd_log("Downloading update " .. tostring(target_ver) .. " (ref=" .. tostring(ref) .. ")...")
		H.upd_fetch(urls, 1, 15, function(body)
			return H.upd_validate_script(body, target_ver)
		end, function(ok, body)
			if is_stale() then return end
			if not ok then
				u.st = "err"
				u.err = tostring(body or "dl")
				H.upd_refresh_ui()
				return
			end
			if body:sub(1, 3) == "\239\187\191" then body = body:sub(4) end
			local path = H.upd_script_path()
			local wrote = path ~= nil and H.upd_write_file(path, body) and H.upd_read_file(path) == body
			if not wrote then
				local fname = (path and path:match("([^/]+)$")) or K.UPD_FILE
				local rel_path = "scripts/" .. fname
				if rel_path ~= path and H.upd_write_file(rel_path, body) and H.upd_read_file(rel_path) == body then
					path = rel_path
					wrote = true
				end
			end
			if not wrote then
				H.upd_log("Update write failed: " .. tostring(path or "nil"))
				u.st = "nowrite"
				u.err = "write"
				H.upd_refresh_ui()
				return
			end
			local path_low = path:lower()
			local all_files = H.upd_scan_files(true)
			for i = 1, #all_files do
				local f = all_files[i]
				if f.path:lower() ~= path_low then
					if os and type(os.remove) == "function" then os.remove(f.path) end
					if H.upd_read_file(f.path) == nil then
						H.upd_log("Cleaned duplicate after update: " .. f.name)
					end
				end
			end
			H.upd_kv_set("upd_post_ver", target_ver)
			u.st = "ready"
			u.pending_reload = true
			local in_game_now = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
			u.force_reload = (manual and not in_game_now) and true or false
			u.reload_at = os.clock() + 1.2
			if u.card_open then u.card_mode = "ready" end
			H.upd_refresh_ui()
			if Render and type(Render.CenteredNotification) == "function" then
				Render.CenteredNotification(string.format(L("arp_upd_toast_ready"), target_ver), 5.0)
			end
		end, is_stale)
	end
	if u.head_sha and #u.head_sha == 40 then
		start_download(u.head_sha)
	else
		H.upd_resolve_head_ref(start_download, is_stale)
	end
end

function H.upd_check(manual)
	local u = state.upd
	local clk = os.clock()
	if u.st == "downloading" and (clk - (u.busy_since or 0)) <= 125 then return end
	if u.st == "checking" and (clk - (u.busy_since or 0)) <= (manual and 4 or 30) then return end
	local mode = ui.upd_mode and ui.upd_mode:Get() or 0
	if not manual and mode == 2 then return end
	u.req_id = (u.req_id or 0) + 1
	local my_id = u.req_id
	u.st = "checking"
	u.busy_since = clk
	H.upd_refresh_ui()
	local is_stale = function() return u.req_id ~= my_id end
	H.upd_resolve_head_ref(function(ref)
		if is_stale() then return end
		local urls = {}
		if ref and ref ~= "" and ref ~= "main" then
			for _, m in ipairs(K.UPD_MIRRORS) do
				urls[#urls + 1] = H.upd_mirror_url(m, ref, "version.txt")
			end
		end
		for _, m in ipairs(K.UPD_MIRRORS) do
			urls[#urls + 1] = H.upd_mirror_url(m, "main", "version.txt")
		end
		H.upd_fetch(urls, 1, 6, function(body)
			return H.upd_parse_ver(body) ~= nil and not body:find("<")
		end, function(ok, body)
			if is_stale() then return end
			if not ok then
				u.st = "err"
				u.err = tostring(body or "ver")
				H.upd_refresh_ui()
				return
			end
			local rv_t = H.upd_parse_ver(body)
			local cv_t = H.upd_parse_ver(K.VERSION)
			if not rv_t or not cv_t then
				u.st = "err"
				H.upd_refresh_ui()
				return
			end
			local rv = string.format("v%d.%d.%d", rv_t[1], rv_t[2], rv_t[3])
			if H.upd_ver_cmp(rv_t, cv_t) <= 0 then
				u.checked_latest = true
				u.st = u.pending_reload and "ready" or "idle"
				H.upd_refresh_ui()
				H.upd_fetch_remote_history(nil, ref)
				if manual and not u.pending_reload and Render and type(Render.CenteredNotification) == "function" then
					Render.CenteredNotification(string.format(L("arp_upd_toast_latest"), K.VERSION), 4.0)
				end
				return
			end
			u.latest = rv
			local cur_mode = ui.upd_mode and ui.upd_mode:Get() or 0
			if cur_mode == 1 then
				H.upd_install(rv, manual)
				return
			end
			u.st = "avail"
			H.upd_refresh_ui()
			if manual then
				u.auto_shown = rv
				H.upd_open_card("avail")
			end
			H.upd_fetch_changelog(rv, function(notes)
				if is_stale() then return end
				u.remote_notes = notes
				u.layout_cache = nil
				local skip_ver = tostring(H.upd_kv_get("upd_skip_ver", "") or "")
				local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
				if manual then
					if not u.card_open then H.upd_open_card("avail") end
				elseif (not in_game) and rv ~= skip_ver and u.auto_shown ~= rv then
					u.auto_shown = rv
					H.upd_open_card("avail")
				elseif u.notified ~= rv then
					u.notified = rv
					if Render and type(Render.CenteredNotification) == "function" then
						Render.CenteredNotification(string.format(L("arp_upd_toast_avail"), rv), 6.0)
					end
				end
			end, ref)
		end, is_stale)
	end, is_stale)
end

function H.upd_dedup_on_load()
	local u = state.upd
	local removed, locked, need_reload = H.upd_consolidate_files()
	u.dup_warn = (locked > 0) and locked or nil
	if locked > 0 and Render and type(Render.CenteredNotification) == "function" then
		Render.CenteredNotification(string.format(L("arp_upd_toast_dedup_lock"), locked), 9.0)
	end
	if removed > 0 then
		if need_reload then
			H.upd_kv_set("dup_cleaned", tostring(removed))
			local now_ts = (os and type(os.time) == "function") and os.time() or 0
			local last_ts = tonumber(H.upd_kv_get("dup_reload_at", 0)) or 0
			if now_ts == 0 or (now_ts - last_ts) >= 60 then
				u.dup_reload_at = os.clock() + 1.0
				u.pending_reload = true
			elseif Render and type(Render.CenteredNotification) == "function" then
				Render.CenteredNotification(string.format(L("arp_upd_toast_dedup"), removed), 7.0)
			end
		elseif Render and type(Render.CenteredNotification) == "function" then
			Render.CenteredNotification(string.format(L("arp_upd_toast_dedup"), removed), 7.0)
		end
	end
	local prev_cleaned = tonumber(H.upd_kv_get("dup_cleaned", "")) or 0
	if prev_cleaned > 0 and not u.dup_reload_at then
		H.upd_kv_set("dup_cleaned", nil)
		if Render and type(Render.CenteredNotification) == "function" then
			Render.CenteredNotification(string.format(L("arp_upd_toast_dedup"), prev_cleaned), 7.0)
		end
	end
end

function H.upd_tick()
	local u = state.upd
	local clk = os.clock()
	if clk - (u.last_tick or 0) < 0.05 then return end
	u.last_tick = clk
	local lang = loc.GetLanguage()
	local cur_mode_ui = ui.upd_mode and ui.upd_mode:Get() or 0
	if u.last_lang ~= lang or u.last_mode ~= cur_mode_ui then
		H.upd_refresh_ui()
	end
	local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
	if (not u.post_checked) and not in_game then
		u.post_checked = true
		local pv = tostring(H.upd_kv_get("upd_post_ver", "") or "")
		if pv == K.VERSION then
			H.upd_kv_set("upd_post_ver", nil)
			H.upd_open_card("done")
			H.upd_fetch_remote_history()
		end
	end
	if u.dup_reload_at and clk >= u.dup_reload_at and not in_game then
		u.dup_reload_at = nil
		local now_ts = (os and type(os.time) == "function") and os.time() or 0
		if now_ts > 0 then H.upd_kv_set("dup_reload_at", now_ts) end
		if Engine and type(Engine.ReloadScriptSystem) == "function" then
			Engine.ReloadScriptSystem()
		end
		return
	end
	if u.pending_reload and u.reload_at and clk >= u.reload_at then
		if (not in_game) or u.force_reload then
			u.reload_at = nil
			if Engine and type(Engine.ReloadScriptSystem) == "function" then
				Engine.ReloadScriptSystem()
			end
			return
		end
	end
	if cur_mode_ui == 2 then return end
	if u.first then
		if clk - u.start_clock >= 2.0 then
			u.first = false
			u.next_tick = clk + K.UPD_CHECK_SEC
			H.upd_check(false)
		end
	elseif clk >= u.next_tick then
		u.next_tick = clk + K.UPD_CHECK_SEC
		H.upd_check(false)
	end
end

local function upd_col_alpha(c, mul)
	local a = math.floor((c and c.a or 255) * H.clamp(mul or 1, 0, 1))
	return Color(c and c.r or 255, c and c.g or 255, c and c.b or 255, a)
end

local function upd_center_text(font, fsz, text, bx, by, bw, bh, col)
	local sz = Render.TextSize(font, fsz, text)
	Render.Text(font, fsz, text, Vec2(bx + (bw - sz.x) * 0.5, by + (bh - sz.y) * 0.5), col)
end

function H.upd_draw_btn(id, bx, by, bw, bh, label, accent_fill, e, ac)
	local hov = Input.IsCursorInRect(bx, by, bw, bh)
	local u = state.upd
	u.btns[#u.btns + 1] = { id = id, x = bx, y = by, w = bw, h = bh }
	local bg, bdr, txt
	if accent_fill == "primary" then
		local boost = hov and 18 or 0
		bg = Color(math.min(255, ac.r + boost), math.min(255, ac.g + boost), math.min(255, ac.b + boost), math.floor((hov and 245 or 220) * e))
		bdr = Color(math.min(255, ac.r + 25), math.min(255, ac.g + 25), math.min(255, ac.b + 25), math.floor(235 * e))
		txt = Color(255, 255, 255, math.floor(255 * e))
	elseif accent_fill == "soft" then
		bg = Color(255, 255, 255, math.floor((hov and 26 or 14) * e))
		bdr = Color(255, 255, 255, math.floor((hov and 48 or 24) * e))
		txt = Color(230, 234, 242, math.floor(245 * e))
	else
		bg = Color(255, 255, 255, math.floor((hov and 16 or 6) * e))
		bdr = Color(255, 255, 255, math.floor((hov and 30 or 12) * e))
		txt = Color(175, 182, 196, math.floor((hov and 245 or 200) * e))
	end
	Render.FilledRect(Vec2(bx, by), Vec2(bx + bw, by + bh), bg, 6, Enum.DrawFlags.RoundCornersAll)
	Render.Rect(Vec2(bx, by), Vec2(bx + bw, by + bh), bdr, 6, Enum.DrawFlags.RoundCornersAll, 1)
	upd_center_text(R.font_panel, 13, label, bx, by, bw, bh, txt)
end

function H.upd_draw_card()
	local u = state.upd
	if not u.card_open then
		if u.card_rect ~= nil then
			u.card_rect = nil
			u.btns = {}
			u.sb_rect = nil
			u.sb_drag = nil
		end
		return
	end
	local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
	if in_game and u.card_mode == "done" then
		u.card_open = false
		u.card_rect = nil
		u.btns = {}
		u.sb_rect = nil
		u.sb_drag = nil
		return
	end
	R.ensure_fonts()
	local scr = Render.ScreenSize()
	local theme = R.get_theme()
	local ac = theme.primary
	local clk = os.clock()
	local t = H.clamp((clk - (u.card_opened_at or clk)) / 0.18, 0, 1)
	local inv_t = 1 - t
	local e = 1 - inv_t * inv_t * inv_t

	local w = 368
	local pad = 16
	local text_w = w - pad * 2 - 26
	local layout = H.upd_get_layout(text_w)
	local wrapped_secs = layout.sections
	local multi_ver = layout.multi_ver
	local content_h = layout.content_h
	local max_view_h = math.max(150, math.min(310, math.floor(scr.y * 0.42)))
	local view_h = math.min(content_h, max_view_h)
	u.max_scroll = math.max(0, content_h - view_h)
	u.scroll = H.clamp(u.scroll or 0, 0, u.max_scroll)

	local is_dl = (u.st == "downloading")
	local is_ready = (u.pending_reload == true) or (u.card_mode == "ready")
	local is_avail = (u.card_mode == "avail") and (not is_ready)
	local extra_h = (is_dl or is_ready) and 28 or 0
	local header_h = 46
	local footer_h = 30
	local h = pad + header_h + 10 + view_h + extra_h + 10 + footer_h + pad

	local px = math.max(12, math.floor(scr.x - w - 20))
	local py = math.floor(64 + (1 - e) * 8)
	u.card_rect = { x = px, y = py, w = w, h = h }
	u.btns = {}

	-- Shadow + Card background + Outline + Top accent line
	Render.FilledRect(Vec2(px - 2, py + 3), Vec2(px + w + 2, py + h + 5), Color(0, 0, 0, math.floor(105 * e)), 12, Enum.DrawFlags.RoundCornersAll)
	Render.FilledRect(Vec2(px, py), Vec2(px + w, py + h), upd_col_alpha(theme.bg, e * 0.96), 10, Enum.DrawFlags.RoundCornersAll)
	Render.Rect(Vec2(px, py), Vec2(px + w, py + h), upd_col_alpha(theme.outline, e), 10, Enum.DrawFlags.RoundCornersAll, 1.0)
	Render.FilledRect(Vec2(px + 12, py), Vec2(px + w - 12, py + 2), upd_col_alpha(ac, 0.88 * e), 1, Enum.DrawFlags.RoundCornersAll)

	local ix = px + pad
	local iy = py + pad + 2
	if R.armlet_img then
		Render.Image(R.armlet_img, Vec2(ix, iy), Vec2(24, 24), Color(255, 255, 255, math.floor(255 * e)), 5, Enum.DrawFlags.RoundCornersAll, Vec2(0, 0), Vec2(1, 1), 0)
	end

	local tx = ix + 34
	Render.Text(R.font_panel, 15, L("arp_upd_card_title"), Vec2(tx, py + pad - 1), upd_col_alpha(theme.text, e))
	local sub_key = "arp_upd_card_sub_cur"
	if u.card_mode == "done" or is_ready then
		sub_key = "arp_upd_card_sub_done"
	elseif is_avail then
		sub_key = "arp_upd_card_sub_avail"
	end
	Render.Text(R.font_panel, 13, L(sub_key), Vec2(tx, py + pad + 17), upd_col_alpha(theme.subtext, e))

	local pill_text = K.VERSION
	local pill_col = upd_col_alpha(ac, e)
	local pill_bg = upd_col_alpha(ac, 0.16 * e)
	if is_avail or is_dl then
		pill_text = K.VERSION .. " -> " .. tostring(u.latest or K.VERSION)
	elseif is_ready or u.card_mode == "done" then
		pill_text = tostring(u.latest or K.VERSION)
		pill_col = upd_col_alpha(theme.active, e)
		pill_bg = upd_col_alpha(theme.active, 0.16 * e)
	end
	local psz = Render.TextSize(R.font_panel, 12, pill_text)
	local pw = psz.x + 14
	local ph = 20
	local cx = px + w - pad - 20
	local cy = py + pad + 1
	local pbx = cx - pw - 8
	local pby = cy + 1
	Render.FilledRect(Vec2(pbx, pby), Vec2(pbx + pw, pby + ph), pill_bg, 5, Enum.DrawFlags.RoundCornersAll)
	upd_center_text(R.font_panel, 12, pill_text, pbx, pby, pw, ph, pill_col)

	local xhov = Input.IsCursorInRect(cx, cy, 20, 20)
	u.btns[#u.btns + 1] = { id = "close", x = cx, y = cy, w = 20, h = 20 }
	Render.FilledRect(Vec2(cx, cy), Vec2(cx + 20, cy + 20), upd_col_alpha(theme.btn_bg, (xhov and 0.95 or 0.55) * e), 5, Enum.DrawFlags.RoundCornersAll)
	upd_center_text(R.font_icon, 12, "\u{f00d}", cx, cy, 20, 20, upd_col_alpha(xhov and theme.primary or theme.subtext, e))

	local div_y = py + pad + header_h
	Render.FilledRect(Vec2(px + pad, div_y), Vec2(px + w - pad, div_y + 1), Color(255, 255, 255, math.floor(16 * e)))

	local body_top = div_y + 10
	local body_bot = body_top + view_h
	if (u.max_scroll or 0) > 0 and content_h > 0 then
		local trk_x = px + w - 12
		local trk_y0 = body_top + 2
		local trk_h = math.max(24, view_h - 4)
		local th_h = math.max(24, math.floor(trk_h * (view_h / content_h)))
		local travel = math.max(1, trk_h - th_h)
		if u.sb_drag then
			if Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true) then
				local _, cur_my = Input.GetCursorPos()
				local new_ty = H.clamp(cur_my - (u.sb_drag.grab or 0), trk_y0, trk_y0 + travel)
				u.scroll = H.clamp(((new_ty - trk_y0) / travel) * u.max_scroll, 0, u.max_scroll)
			else
				u.sb_drag = nil
			end
		end
		local th_y = trk_y0 + math.floor(travel * ((u.scroll or 0) / u.max_scroll))
		u.sb_rect = {
			x = trk_x - 8,
			y = trk_y0 - 4,
			w = 20,
			h = trk_h + 8,
			trk_x = trk_x,
			trk_y0 = trk_y0,
			trk_h = trk_h,
			th_y = th_y,
			th_h = th_h,
			travel = travel,
		}
	else
		u.sb_rect = nil
		u.sb_drag = nil
	end

	local scroll_px = math.floor(u.scroll or 0)
	local base_y = body_top - scroll_px
	local vis_top = scroll_px - 24
	local vis_bot = scroll_px + view_h + 24
	local col_cur_bg = Color(ac.r, ac.g, ac.b, math.floor(38 * e))
	local col_cur_fg = Color(ac.r, ac.g, ac.b, math.floor(240 * e))
	local col_old_bg = Color(255, 255, 255, math.floor(16 * e))
	local col_old_fg = Color(175, 182, 196, math.floor(225 * e))
	local col_rule = Color(255, 255, 255, math.floor(14 * e))
	local col_dot = Color(ac.r, ac.g, ac.b, math.floor(235 * e))
	local col_txt = Color(224, 228, 236, math.floor(245 * e))
	Render.PushClip(Vec2(px + pad, body_top), Vec2(px + w - pad, body_bot), false)
	for s_i = 1, #wrapped_secs do
		local sec = wrapped_secs[s_i]
		if sec.y0 > vis_bot then break end
		if sec.y1 >= vis_top then
			if multi_ver then
				local sy = base_y + sec.y0
				if sy + 20 >= body_top and sy <= body_bot then
					local vpw = sec.vpw
					local is_cur_v = (s_i == 1)
					Render.FilledRect(Vec2(px + pad, sy), Vec2(px + pad + vpw, sy + 18), is_cur_v and col_cur_bg or col_old_bg, 4, Enum.DrawFlags.RoundCornersAll)
					Render.Text(R.font_b, 11, sec.ver, Vec2(px + pad + 6, sy + 2), is_cur_v and col_cur_fg or col_old_fg)
					Render.FilledRect(Vec2(px + pad + vpw + 8, sy + 9), Vec2(px + w - pad - 10, sy + 10), col_rule)
				end
			end
			local w_bullets = sec.bullets
			for b_i = 1, #w_bullets do
				local b = w_bullets[b_i]
				if b.y0 > vis_bot then break end
				if b.y1 >= vis_top then
					local by = base_y + b.y0
					Render.FilledCircle(Vec2(px + pad + 4, by + 8), 2.5, col_dot)
					local lines = b.lines
					for j = 1, #lines do
						local ly = by + (j - 1) * 17
						if ly + 17 >= body_top and ly <= body_bot then
							Render.Text(R.font_n, 13, lines[j], Vec2(px + pad + 14, ly), col_txt)
						end
					end
				end
			end
		end
	end
	Render.PopClip()

	if u.sb_rect then
		local sb = u.sb_rect
		local sb_hov = (u.sb_drag ~= nil) or Input.IsCursorInRect(sb.x, sb.y, sb.w, sb.h)
		Render.FilledRect(Vec2(sb.trk_x, sb.trk_y0), Vec2(sb.trk_x + 6, sb.trk_y0 + sb.trk_h), Color(255, 255, 255, math.floor((sb_hov and 28 or 18) * e)), 3, Enum.DrawFlags.RoundCornersAll)
		Render.FilledRect(Vec2(sb.trk_x, sb.th_y), Vec2(sb.trk_x + 6, sb.th_y + sb.th_h), Color(ac.r, ac.g, ac.b, math.floor((sb_hov and 245 or 185) * e)), 3, Enum.DrawFlags.RoundCornersAll)
	end

	local y = body_bot
	if is_dl then
		Render.Text(R.font_n, 12, L("arp_upd_card_dl"), Vec2(px + pad, y), Color(180, 186, 198, math.floor(240 * e)))
		local bar_y = y + 17
		local bar_w = w - pad * 2
		Render.FilledRect(Vec2(px + pad, bar_y), Vec2(px + pad + bar_w, bar_y + 4), Color(255, 255, 255, math.floor(20 * e)), 2, Enum.DrawFlags.RoundCornersAll)
		local seg_w = math.floor(bar_w * 0.35)
		local travel = bar_w - seg_w
		local phase = (clk * 1.4) % 1
		local sx = px + pad + math.floor(travel * phase)
		Render.FilledRect(Vec2(sx, bar_y), Vec2(sx + seg_w, bar_y + 4), Color(ac.r, ac.g, ac.b, math.floor(235 * e)), 2, Enum.DrawFlags.RoundCornersAll)
	elseif is_ready then
		Render.Text(R.font_n, 12, L("arp_upd_card_ready"), Vec2(px + pad, y + 4), Color(94, 224, 140, math.floor(245 * e)))
	end

	local fy = py + h - pad - footer_h
	local inner_w = w - pad * 2
	if is_ready then
		local bw1 = math.floor((inner_w - 8) * 0.6)
		local bw2 = inner_w - 8 - bw1
		H.upd_draw_btn("reload", px + pad, fy, bw1, footer_h, L("arp_upd_btn_reload"), "primary", e, ac)
		H.upd_draw_btn("later", px + pad + bw1 + 8, fy, bw2, footer_h, L("arp_upd_btn_later"), "soft", e, ac)
	elseif is_avail then
		local gap = 6
		local bw3 = math.floor((inner_w - gap * 2) * 0.30)
		local bw2 = math.floor((inner_w - gap * 2) * 0.28)
		local bw1 = inner_w - gap * 2 - bw2 - bw3
		H.upd_draw_btn("update", px + pad, fy, bw1, footer_h, L("arp_upd_btn_update"), "primary", e, ac)
		H.upd_draw_btn("later", px + pad + bw1 + gap, fy, bw2, footer_h, L("arp_upd_btn_later"), "soft", e, ac)
		H.upd_draw_btn("skip", px + pad + bw1 + gap + bw2 + gap, fy, bw3, footer_h, L("arp_upd_btn_skip"), "ghost", e, ac)
	else
		H.upd_draw_btn("ok", px + pad, fy, inner_w, footer_h, L("arp_upd_btn_ok"), "soft", e, ac)
	end
end

function H.upd_on_key(data)
	local u = state.upd
	if not u.card_open or not data then return true end
	if data.key == Enum.ButtonCode.KEY_ESCAPE and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
		u.card_open = false
		u.sb_drag = nil
		return false
	end
	local mx, my = Input.GetCursorPos()
	local r = u.card_rect
	local inside = r and mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h
	local is_scroll_up = (data.event == Enum.EKeyEvent.EKeyEvent_SCROLL_UP)
		or (data.key == Enum.ButtonCode.KEY_MWHEELUP and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN)
	local is_scroll_down = (data.event == Enum.EKeyEvent.EKeyEvent_SCROLL_DOWN)
		or (data.key == Enum.ButtonCode.KEY_MWHEELDOWN and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN)
	if (is_scroll_up or is_scroll_down) and inside then
		if (u.max_scroll or 0) > 0 then
			local step = is_scroll_up and -42 or 42
			u.scroll = H.clamp((u.scroll or 0) + step, 0, u.max_scroll)
		end
		return false
	end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN and (u.max_scroll or 0) > 0 and (inside or not Heroes.GetLocal()) then
		if data.key == Enum.ButtonCode.KEY_UP or data.key == Enum.ButtonCode.KEY_DOWN
			or data.key == Enum.ButtonCode.KEY_PAGEUP or data.key == Enum.ButtonCode.KEY_PAGEDOWN
		then
			local kstep = (data.key == Enum.ButtonCode.KEY_UP) and -34
				or (data.key == Enum.ButtonCode.KEY_DOWN) and 34
				or (data.key == Enum.ButtonCode.KEY_PAGEUP) and -140
				or 140
			u.scroll = H.clamp((u.scroll or 0) + kstep, 0, u.max_scroll)
			return false
		end
	end
	if data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
		local sb = u.sb_rect
		if sb and (u.max_scroll or 0) > 0 and mx >= sb.x and mx <= sb.x + sb.w and my >= sb.y and my <= sb.y + sb.h then
			if my >= sb.th_y and my <= sb.th_y + sb.th_h then
				u.sb_drag = { grab = my - sb.th_y }
			else
				local new_ty = H.clamp(my - sb.th_h * 0.5, sb.trk_y0, sb.trk_y0 + sb.travel)
				u.scroll = H.clamp(((new_ty - sb.trk_y0) / sb.travel) * u.max_scroll, 0, u.max_scroll)
				u.sb_drag = { grab = sb.th_h * 0.5 }
			end
			u.mouse_down = true
			return false
		end
		if inside then
			u.mouse_down = true
			return false
		end
		return true
	elseif data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
		if u.sb_drag then
			u.sb_drag = nil
			u.mouse_down = false
			return false
		end
		if not u.mouse_down and not inside then return true end
		u.mouse_down = false
		if inside then
			for i = 1, #u.btns do
				local b = u.btns[i]
				if mx >= b.x and mx <= b.x + b.w and my >= b.y and my <= b.y + b.h then
					if b.id == "close" or b.id == "later" or b.id == "ok" then
						u.card_open = false
					elseif b.id == "skip" then
						if u.latest then H.upd_kv_set("upd_skip_ver", u.latest) end
						u.card_open = false
					elseif b.id == "update" then
						if u.latest then H.upd_install(u.latest, true) end
					elseif b.id == "reload" then
						if Engine and type(Engine.ReloadScriptSystem) == "function" then
							Engine.ReloadScriptSystem()
						end
					end
					break
				end
			end
			return false
		end
	end
	return true
end

if ui.upd_check then
	ui.upd_check:SetCallback(function()
		H.upd_check(true)
	end)
end
if ui.upd_changelog then
	ui.upd_changelog:SetCallback(function()
		local u = state.upd
		if u.card_open then
			u.card_open = false
			return
		end
		local mode = u.pending_reload and "ready" or ((u.st == "avail") and "avail" or "whatsnew")
		H.upd_open_card(mode)
		if mode == "avail" or mode == "ready" then
			H.upd_fetch_changelog(u.latest, function(notes)
				if notes then
					u.remote_notes = notes
					u.layout_cache = nil
				end
			end)
		else
			H.upd_fetch_remote_history()
		end
	end)
end
if ui.upd_reload then
	ui.upd_reload:SetCallback(function()
		if Engine and type(Engine.ReloadScriptSystem) == "function" then
			Engine.ReloadScriptSystem()
		end
	end)
end

-- ============================================================================
-- Draggable HUD Pill & World Indicator (Ultra-Light, Cached Font Metrics)
-- ============================================================================

function R.text_size(font, sz, txt)
	local k = tostring(font) .. ":" .. tostring(sz) .. ":" .. txt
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

function R.draw_builtin_warning(scr)
	if not ui.warn_builtin:Get() or state.builtin_conflict ~= true then return end
	local f = R.font_b or R.f_bold
	local main_txt = L("arp_ui_builtin_warn")
	local sub_txt = L("arp_ui_builtin_warn_sub")
	local fs1 = math.max(24, math.floor(scr.y * 0.030))
	local fs2 = math.max(15, math.floor(scr.y * 0.017))
	local s1 = Render.TextSize(f, fs1, main_txt)
	local s2 = Render.TextSize(f, fs2, sub_txt)
	local box_w = math.max(s1.x, s2.x) + 36
	local box_h = s1.y + s2.y + 24
	local bx = math.floor((scr.x - box_w) * 0.5)
	local by = math.floor(scr.y * 0.38 - box_h * 0.5)

	Render.FilledRect(Vec2(bx, by), Vec2(bx + box_w, by + box_h), Color(20, 6, 8, 220), 10)
	Render.Rect(Vec2(bx, by), Vec2(bx + box_w, by + box_h), Color(255, 50, 50, 245), 10, Enum.DrawFlags.None, 2.0)

	local x1 = math.floor((scr.x - s1.x) * 0.5)
	local y1 = by + 10
	Render.Text(f, fs1, main_txt, Vec2(x1 + 2, y1 + 2), Color(0, 0, 0, 220))
	Render.Text(f, fs1, main_txt, Vec2(x1, y1), Color(255, 52, 52, 255))

	local x2 = math.floor((scr.x - s2.x) * 0.5)
	local y2 = y1 + s1.y + 4
	Render.Text(f, fs2, sub_txt, Vec2(x2 + 1, y2 + 1), Color(0, 0, 0, 200))
	Render.Text(f, fs2, sub_txt, Vec2(x2, y2), Color(255, 195, 195, 245))
end

function R.draw_hud_pill(me, armlet, scr, now)
	if not ui.hud_enable:Get() then return end
	R.load_hud_pos(scr)

	local sc = (ui.hud_scale:Get() or 100) / 100.0
	local compact = ui.hud_compact:Get()
	local is_on = H.is_armlet_on(me, armlet)
	local ramp_rem = math.max(0, state.ramp_until - now)

	local show_threats = (not compact) and ui.hud_threats:Get() and (#state.top_threats > 0)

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

	local pad = math.floor(12 * sc)
	local fs_big = math.max(10, math.floor(14 * sc))
	local fs_sm = math.max(9, math.floor(11 * sc))
	local font_b = R.font_b or R.f_bold
	local font_n = R.font_n or R.f_reg

	local title = (state.is_sabatons and "SABATONS  " or "ARMLET  ") .. status_txt
	local dt_t = state.dot_active and L("arp_ui_dot") or ""
	local net_t = string.format("%dms · %dfps", math.floor(H.ping() * 1000 + 0.5), math.floor(1.0 / H.frame_dt() + 0.5))
	local thr_txt
	if compact then
		thr_txt = string.format("%d HP", state.dyn_thr)
	else
		thr_txt = string.format("%s: %d HP", L("arp_ui_thr"), state.dyn_thr)
	end
	local surv_txt = compact and string.format("%d%%", surv) or string.format("%s %d%%", L("arp_ui_surv"), surv)

	-- Dynamic pill width so labels NEVER overlap or vanish when Armlet is ON!
	local content_w = math.floor((compact and 148 or 224) * sc)
	if compact then
		local w2 = R.text_size(font_b, fs_big, thr_txt).x + R.text_size(font_b, fs_big, surv_txt).x + math.floor(14 * sc)
		content_w = math.max(content_w, w2)
	else
		local r1_right = R.text_size(font_n, fs_sm - 1, net_t).x + (state.dot_active and (R.text_size(font_b, fs_sm, dt_t).x + 8) or 0)
		local w1 = R.text_size(font_b, fs_sm, title).x + r1_right + math.floor(14 * sc)
		local w2 = R.text_size(font_b, fs_big, thr_txt).x + R.text_size(font_b, fs_big, surv_txt).x + math.floor(16 * sc)
		content_w = math.max(content_w, w1, w2)
		if show_threats then
			for i = 1, #state.top_threats do
				local th = state.top_threats[i]
				local nm = th.name:sub(1, 14)
				local dm = string.format("-%d", th.dmg)
				local wt = R.text_size(font_n, fs_sm, nm).x + R.text_size(font_b, fs_sm, dm).x + math.floor(14 * sc)
				if wt > content_w then content_w = wt end
			end
		end
	end

	local w = math.floor(content_w + pad * 2)
	local base_h = math.floor((compact and 38 or 54) * sc)
	local extra_h = show_threats and math.floor((12 + #state.top_threats * 14) * sc) or 0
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

	local r = math.floor(10 * sc)
	local bg = Color(14, 16, 22, 228)
	local border = (now - state.last_toggle_flash_at <= 0.45) and Color(255, 120, 90, 235) or Color(accent.r, accent.g, accent.b, 155)

	Render.FilledRect(Vec2(x, y), Vec2(x + w, y + h), bg, r)
	Render.Rect(Vec2(x, y), Vec2(x + w, y + h), border, r, Enum.DrawFlags.None, 1.4)
	Render.FilledRect(Vec2(x + 2, y + 6), Vec2(x + 5, y + h - 6), accent, 2)

	if compact then
		Render.Text(font_b, fs_big, thr_txt, Vec2(x + pad, y + math.floor(10 * sc)), Color(245, 248, 255, 255))
		local s2 = R.text_size(font_b, fs_big, surv_txt)
		Render.Text(font_b, fs_big, surv_txt, Vec2(x + w - pad - s2.x, y + math.floor(10 * sc)), surv_col)
	else
		local top_y = y + math.floor(7 * sc)
		Render.Text(font_b, fs_sm, title, Vec2(x + pad, top_y), accent)

		local rx = x + w - pad
		local ns = R.text_size(font_n, fs_sm - 1, net_t)
		rx = rx - ns.x
		Render.Text(font_n, fs_sm - 1, net_t, Vec2(rx, top_y), Color(165, 175, 195, 200))
		if state.dot_active then
			local s = R.text_size(font_b, fs_sm, dt_t)
			rx = rx - s.x - 8
			Render.Text(font_b, fs_sm, dt_t, Vec2(rx, top_y), Color(185, 125, 255, 255))
		end

		local row2_y = y + math.floor(25 * sc)
		Render.Text(font_b, fs_big, thr_txt, Vec2(x + pad, row2_y), Color(245, 248, 255, 255))
		local ss = R.text_size(font_b, fs_big, surv_txt)
		Render.Text(font_b, fs_big, surv_txt, Vec2(x + w - pad - ss.x, row2_y), surv_col)

		if show_threats then
			local cur_y = y + base_h
			Render.FilledRect(Vec2(x + pad, cur_y - 2), Vec2(x + w - pad, cur_y - 1), Color(255, 255, 255, 28), 0)
			cur_y = cur_y + math.floor(4 * sc)
			for i = 1, #state.top_threats do
				local th = state.top_threats[i]
				local nm = th.name:sub(1, 14)
				local dm = string.format("-%d", th.dmg)
				local col = th.active and Color(255, 110, 100, 255) or Color(200, 208, 224, 225)
				Render.Text(font_n, fs_sm, nm, Vec2(x + pad, cur_y), col)
				local ds = R.text_size(font_b, fs_sm, dm)
				Render.Text(font_b, fs_sm, dm, Vec2(x + w - pad - ds.x, cur_y), col)
				cur_y = cur_y + math.floor(14 * sc)
			end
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

-- ============================================================================
-- Umbrella Script Callbacks
-- ============================================================================
local script = {}

function script.OnScriptsLoaded()
	H.upd_dedup_on_load()
	H.upd_refresh_ui()
	H.dbg("Loaded Armlet Pro " .. K.VERSION)
end

function H.combat_step(from_frame)
	local clk = os.clock()
	if (clk - (state.last_fast_clk or 0)) < 0.004 then return end
	state.last_fast_clk = clk
	if not from_frame then
		if state.last_upd_clk > 0 then
			local c_dt = clk - state.last_upd_clk
			if c_dt > 0.001 and c_dt < 0.25 then
				state.meas_frame_dt = state.meas_frame_dt * 0.72 + c_dt * 0.28
			end
		end
		state.last_upd_clk = clk
	else
		if state.last_upd_clk > 0 then
			local c_dt = clk - state.last_upd_clk
			if c_dt > 0.001 and c_dt < 0.25 then
				state.meas_frame_dt = state.meas_frame_dt * 0.80 + c_dt * 0.20
			end
		end
		state.last_upd_clk = clk
	end

	if not ui.enable:Get() then return end
	if not Engine.IsInGame() then return end
	if GameRules and type(GameRules.IsPaused) == "function" and GameRules.IsPaused() then return end

	local me = Heroes.GetLocal()
	if not me then return end
	local now = H.now()

	-- Demo / replay reset guard
	if state.last_game_time and (now + 5.0) < state.last_game_time then
		state.projs = {}
		state.linear_projs = {}
		state.cast_threats = {}
		state.enemy_swings = {}
		state.enemy_rhythm = {}
		state.enemy_close = {}
		state.dot_dps = 0
		state.toggle_fsm = nil
		state.last_hp = nil
		state.obs_hit_a = 0
		state.obs_hit_b = 0
		state.obs_hit_at = -99
	end
	state.last_game_time = now

	if not Entity.IsAlive(me) then
		if state.was_alive then
			state.was_alive = false
			local armlet_d = H.get_armlet(me)
			local is_on_d = armlet_d and H.is_armlet_on(me, armlet_d) or false
			local has_mod_d = H.has_armlet_mod(me)
			local cd_d = armlet_d and (Ability.GetCooldown(armlet_d) or 0) or -1
			local dt_off = (state.toggle_off_clk or 0) > 0 and (clk - state.toggle_off_clk) or -1
			local dt_reon = (state.toggle_on_clk or 0) > 0 and (clk - state.toggle_on_clk) or -1
			local dt_hit = (state.last_hit_at or 0) > 0 and (now - state.last_hit_at) or -1
			local in_rec = clk < (state.recover_until_clk or 0)
			H.dbg(string.format(
				"HERO DIED! prev_hp=%s thr=%d fsm=%s on=%s mod=%s cd=%.3f dt_off=%.3f dt_reon=%.3f dt_hit=%.3f reason=%s in_rec=%s",
				tostring(state.last_hp), math.floor(state.dyn_thr or 0), tostring(state.toggle_fsm),
				tostring(is_on_d), tostring(has_mod_d), cd_d, dt_off, dt_reon, dt_hit,
				tostring(state.last_toggle_reason), tostring(in_rec)
			))
		end
		state.toggle_fsm = nil
		state.projs = {}
		state.cast_threats = {}
		state.enemy_swings = {}
		state.enemy_rhythm = {}
		state.enemy_close = {}
		state.dot_dps = 0
		state.last_in_danger = false
		state.last_hp = nil
		state.want_atk_target = nil
		state.pending_recast = nil
		return
	end
	state.was_alive = true

	if not from_frame then
		H.check_builtin_conflict(now)
	end

	local armlet = H.get_armlet(me)
	if not armlet then
		state.toggle_fsm = nil
		state.pending_recast = nil
		return
	end

	-- Flush delayed illusion cast right after Armlet has been turned ON!
	if state.pending_recast then
		local pr = state.pending_recast
		if clk >= pr.expire_at then
			state.pending_recast = nil
		elseif clk >= pr.due_at then
			state.pending_recast = nil
			local pl = Players.GetLocal()
			if pl and pr.ability and Ability.IsReady(pr.ability) then
				Player.PrepareUnitOrders(
					pl, pr.order, pr.target, pr.pos or Vector(0, 0, 0), pr.ability,
					Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, me,
					false, false, false, true, K.ORDER_ID, false
				)
				H.dbg("Pre-Enable recast: " .. tostring(Ability.GetName(pr.ability)))
			end
		end
	end

	H.run_armlet_logic(me, armlet, now)
end

function script.OnUpdateEx()
	H.upd_tick()
end

function script.OnFrame()
	H.upd_tick()
	H.combat_step(true)
	H.upd_draw_card()
end

function script.OnThemeUpdate()
	R.theme = nil
	R.theme_at = 0
end

function script.OnUpdate()
	H.combat_step(false)
end

function script.OnPrepareUnitOrders(data)
	if not data or data.identifier == K.ORDER_ID then return true end
	if not ui.enable:Get() or not Engine.IsInGame() then return true end
	local me = Heroes.GetLocal()
	if not me or not Entity.IsAlive(me) then return true end
	if data.npc and not H.same_entity(data.npc, me) then return true end

	local armlet = H.get_armlet(me)
	if not armlet then return true end
	local now = H.now()

	-- 0. Block third-party script Armlet toggles (e.g. built-in 1_heroes_data_system.lua using PASSED_UNIT_ONLY) that turn our Armlet OFF right after RE-ON!
	if data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TOGGLE and data.ability and H.same_entity(data.ability, armlet) then
		local issuer = data.orderIssuer or data.issuer
		local is_script_issuer = Enum and Enum.PlayerOrderIssuer and (issuer == Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY)
		if is_script_issuer or state.toggle_fsm ~= nil or (os.clock() < (state.recover_until_clk or 0)) then
			if is_script_issuer then
				state.ext_toggle_blocked_at = os.clock()
				state.builtin_conflict = true
			end
			H.dbg_gate("ext_toggle", "Blocked external CAST_TOGGLE on Armlet (issuer=" .. tostring(issuer) .. ")")
			return false
		end
	end

	-- 1. Cancel attack orders targeting Blade Mail / Spiked Carapace when HP could risk suicide
	if ui.cancel_attack_bm:Get() and data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_TARGET and data.target then
		local tgt = data.target
		if Entity.IsEntity(tgt) and not Entity.IsSameTeam(me, tgt) then
			if NPC.HasModifier(tgt, "modifier_item_blade_mail_reflect")
				or NPC.HasModifier(tgt, "modifier_nyx_assassin_spiked_carapace") then
				local hp = Entity.GetHealth(me) or 0
				local thr = state.dyn_thr or 300
				local my_raw = (NPC.GetTrueMaximumDamage and NPC.GetTrueMaximumDamage(me)) or 110
				local reflect_est = my_raw * H.armor_mult(me) * 0.85
				if hp <= math.max(thr + 140, 580) or (hp - reflect_est) <= math.max(110, thr) then
					H.dbg("Blocked attack order on Blade Mail! HP=" .. tostring(hp))
					return false
				end
			end
		end
	end

	-- 2. Track combat attacks -> instant Smart Auto-ON!
	if data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_TARGET and data.target then
		if H.is_attack_target_eligible(me, data.target) then
			state.want_atk_target = data.target
			state.want_atk_until = now + 1.4
			state.last_combat_at = now
			local clk = os.clock()
			if H.can_auto_on_now(me, armlet, clk) then
				local mp = Entity.GetAbsOrigin(me)
				local tp = Entity.GetAbsOrigin(data.target)
				local atk_r = (NPC.GetAttackRange(me) or 150) + (NPC.GetAttackRangeBonus(me) or 0) + 220
				if mp and tp and H.dist2d(mp, tp) <= atk_r then
					if H.send_armlet_toggle(me, armlet) then
						local p = H.ping()
						state.toggle_fsm = "auto_on_wait"
						state.toggle_on_at = now
						state.toggle_on_clk = clk
						state.watchdog_until = now + p + 0.28
						state.watchdog_until_clk = clk + p + 0.28
						state.last_order_at = now
						state.last_order_clk = clk
						state.ramp_until = now + K.RAMP_TIME + 0.04
						H.dbg("Auto-ON: Attack order")
					end
				end
			end
		else
			state.want_atk_target = nil
		end
	elseif data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_MOVE then
		if ui.auto_on_atk:Get() or ui.auto_on_obj:Get() then
			state.want_atk_until = now + 1.0
		end
	elseif data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION
		or data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_TARGET
		or data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_STOP
		or data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_HOLD_POSITION then
		state.want_atk_target = nil
		state.want_atk_until = 0
	end

	-- 3. Pre-Enable Armlet BEFORE casting illusion spells / Manta / Illusion Bottle!
	if data.ability and not H.is_armlet_on(me, armlet) then
		local an = Ability.GetName(data.ability)
		if an then
			for i = 1, #K.PRE_ENABLE_ILLS do
				local spec = K.PRE_ENABLE_ILLS[i]
				if spec.ability == an and ui.enable_before_use:Get(spec.menu) then
					local valid_cast = true
					if spec.is_bottle and not H.is_bottle_illusion(data.ability) then
						valid_cast = false
					end
					if valid_cast and Ability.IsReady(data.ability) and H.can_auto_on_now(me, armlet, os.clock()) then
						if H.send_armlet_toggle(me, armlet) then
							local clk = os.clock()
							local p = H.ping()
							state.toggle_fsm = "auto_on_wait"
							state.toggle_on_at = now
							state.toggle_on_clk = clk
							state.watchdog_until = now + p + 0.28
							state.watchdog_until_clk = clk + p + 0.28
							state.last_order_at = now
							state.last_order_clk = clk
							state.last_combat_at = now
							state.ramp_until = now + K.RAMP_TIME + 0.04
							state.pending_recast = {
								order = data.order,
								target = data.target,
								pos = data.position,
								ability = data.ability,
								due_at = clk + 0.035,
								expire_at = clk + 0.35,
							}
							H.dbg("Pre-Enable Armlet before " .. spec.menu)
							return false
						end
					end
					break
				end
			end
		end
	end

	return true
end

function script.OnUnitAnimation(data)
	if not ui.enable:Get() or not Engine.IsInGame() or not data or not data.unit then return end
	local me = Heroes.GetLocal()
	if not me or not Entity.IsAlive(me) then return end
	local seq = tostring(data.sequenceName or ""):lower()
	local act = data.activity
	local is_atk_act = (Enum and Enum.GameActivity and (
		act == Enum.GameActivity.ACT_DOTA_ATTACK
		or act == Enum.GameActivity.ACT_DOTA_ATTACK2
		or act == Enum.GameActivity.ACT_DOTA_ATTACK_EVENT
	))
	local now = H.now()

	-- Track enemy dangerous cast-point spells + exact melee attack windups + phase-locked rhythm!
	if not H.same_entity(data.unit, me) then
		if Entity.IsSameTeam(me, data.unit) then return end
		local idx = Entity.GetIndex(data.unit)
		local mp = Entity.GetAbsOrigin(me)
		local up = Entity.GetAbsOrigin(data.unit)
		if not mp or not up then return end
		local d = H.dist2d(mp, up)

		if ui.melee_sync:Get() and NPC.IsHero(data.unit) and NPC.GetAbilityByActivity then
			local ab = NPC.GetAbilityByActivity(data.unit, act)
			if ab and Ability.GetLevel(ab) > 0 then
				local an = Ability.GetName(ab)
				local dc = an and K.DANGEROUS_CASTS[an]
				local k_key = an and K.ABILITY_DMG[an]
				if (dc or k_key) and d <= ((dc and dc.range or 950) + 150) then
					local cp = (data.castpoint and data.castpoint > 0.02 and data.castpoint < 3.0) and data.castpoint or (Ability.GetCastPoint(ab) or 0.30)
					local raw_s = (dc and dc.dmg_key and Ability.GetLevelSpecialValueFor(ab, dc.dmg_key))
						or (k_key and Ability.GetLevelSpecialValueFor(ab, k_key))
						or (Ability.GetDamage and Ability.GetDamage(ab))
						or (dc and dc.base) or 0
					if raw_s > 0 then
						local mit = H.mitigate(me, raw_s * (1.0 + H.spell_amp(data.unit)), (dc and dc.kind) or "magic")
						state.cast_threats[idx .. "_" .. an] = {
							unit = data.unit,
							name = an,
							dmg = mit,
							hit_at = now + cp,
							expire_at = now + cp + 0.22,
							is_stun = K.STUN_THREATS[an] == true,
						}
					end
				end
			end
		end

		if (not is_atk_act) and (not seq:find("attack", 1, true)) then return end
		if ui.melee_sync:Get() and not NPC.IsRanged(data.unit) and d <= 950 then
			local aps = (NPC.GetAttacksPerSecond and NPC.GetAttacksPerSecond(data.unit)) or 1.0
			local atk_pt = (data.castpoint and data.castpoint > 0.03 and data.castpoint < 1.2)
				and data.castpoint
				or H.clamp(0.45 / math.max(0.35, aps), 0.12, 0.48)
			local arm_m = H.armor_mult(me)
			local mag_m = H.magic_mult(me)
			local blk = H.get_damage_block(me)
			local s_amp = NPC.IsHero(data.unit) and H.spell_amp(data.unit) or 0
			local _, _, _, clean_est = H.unit_hit_damage(data.unit, me, arm_m, mag_m, blk, s_amp, NPC.IsIllusion(data.unit) and 0.42 or 1.0)
			local period = 1.0 / math.max(0.2, aps)
			state.enemy_swings[idx] = {
				unit = data.unit,
				start_at = now,
				hit_at = now + atk_pt,
				expire_at = now + atk_pt + 0.16,
				dmg = clean_est,
			}
			state.enemy_rhythm[idx] = {
				period = period,
				atk_pt = atk_pt,
				last_start = now,
				next_hit_at = now + period + atk_pt,
			}
		end
		return
	end

	if (not is_atk_act) and (not seq:find("attack", 1, true)) then return end

	if not (ui.auto_on_atk:Get() or ui.auto_on_obj:Get()) then return end
	local armlet = H.get_armlet(me)
	local clk = os.clock()
	if not H.can_auto_on_now(me, armlet, clk) then return end

	local mp = Entity.GetAbsOrigin(me)
	if not mp then return end
	local atk_r = (NPC.GetAttackRange(me) or 150) + (NPC.GetAttackRangeBonus(me) or 0) + 180
	local want_on = false
	if ui.auto_on_atk:Get() then
		local near_h = Heroes.InRadius(mp, atk_r, Entity.GetTeamNum(me), Enum.TeamType.TEAM_ENEMY)
		if near_h and #near_h > 0 then
			for i = 1, #near_h do
				local h = near_h[i]
				if h and Entity.IsAlive(h) and not Entity.IsDormant(h) and H.is_facing_pos(me, Entity.GetAbsOrigin(h), 0.25) then
					want_on = true
					break
				end
			end
		end
	end
	if (not want_on) and ui.auto_on_obj:Get() and NPCs and type(NPCs.InRadius) == "function" then
		local near_n = NPCs.InRadius(mp, atk_r + 30, Entity.GetTeamNum(me), Enum.TeamType.TEAM_ENEMY)
		if near_n then
			for i = 1, #near_n do
				local n = near_n[i]
				if n and Entity.IsAlive(n) and (NPC.IsTower(n) or NPC.IsBarracks(n) or (NPC.IsRoshan and NPC.IsRoshan(n)) or Entity.GetClassName(n) == "C_DOTA_BaseNPC_Fort")
					and H.is_facing_pos(me, Entity.GetAbsOrigin(n), 0.25) then
					want_on = true
					break
				end
			end
		end
	end
	if want_on and H.can_auto_on_now(me, armlet, clk) then
		if H.send_armlet_toggle(me, armlet) then
			local p = H.ping()
			state.toggle_fsm = "auto_on_wait"
			state.toggle_on_at = now
			state.toggle_on_clk = clk
			state.watchdog_until = now + p + 0.28
			state.watchdog_until_clk = clk + p + 0.28
			state.last_order_at = now
			state.last_order_clk = clk
			state.last_combat_at = now
			state.ramp_until = now + K.RAMP_TIME + 0.04
			H.dbg("Auto-ON: Attack animation")
		end
	end
end

function script.OnUnitAnimationEnd(data)
	if not data or not data.unit then return end
	local idx = Entity.GetIndex(data.unit)
	local now = H.now()
	local sw = state.enemy_swings[idx]
	-- If attacker cancelled swing early (pump fake), drop it immediately so we don't freeze!
	if sw and (sw.hit_at - now) > 0.04 then
		state.enemy_swings[idx] = nil
	end
	local prefix = tostring(idx) .. "_"
	for k in pairs(state.cast_threats) do
		if k:sub(1, #prefix) == prefix then
			state.cast_threats[k] = nil
		end
	end
end

function script.OnDraw()
	if not ui.enable:Get() or not Engine.IsInGame() then return end
	R.ensure_fonts()
	local scr = Render.ScreenSize()
	R.draw_builtin_warning(scr)

	local me = Heroes.GetLocal()
	if not me or not Entity.IsAlive(me) then return end
	local armlet = H.get_armlet(me)
	if not armlet then return end

	local now = H.now()
	R.draw_hud_pill(me, armlet, scr, now)
	R.draw_world_tag(me, now)
end

function script.OnKeyEvent(data)
	if H.upd_on_key(data) == false then return false end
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
	local is_stun_proj = false
	if data.isAttack then
		if src and Entity.IsNPC(src) then
			local arm_m = H.armor_mult(me)
			local mag_m = H.magic_mult(me)
			local blk = H.get_damage_block(me)
			local illu_m = NPC.IsIllusion(src) and 0.42 or 1.0
			local _, burst = H.unit_hit_damage(src, me, arm_m, mag_m, blk, nil, illu_m)
			dmg = burst
		else
			dmg = H.mitigate(me, 80, "phys")
		end
	else
		local ab = data.ability
		local resolved = false
		if ab then
			local an = Ability.GetName(ab)
			if an and K.STUN_THREATS[an] then is_stun_proj = true end
			local s_amp = (src and Entity.IsNPC(src)) and H.spell_amp(src) or 0
			local raw_ab = (an and K.ABILITY_DMG[an] and Ability.GetLevelSpecialValueFor(ab, K.ABILITY_DMG[an]))
				or (Ability.GetDamage and Ability.GetDamage(ab))
				or 0
			if raw_ab and raw_ab > 0 then
				local kind = "magic"
				local dt = Ability.GetDamageType and Ability.GetDamageType(ab)
				if Enum and Enum.DamageTypes then
					if dt == Enum.DamageTypes.DAMAGE_TYPE_PURE then kind = "pure"
					elseif dt == Enum.DamageTypes.DAMAGE_TYPE_PHYSICAL then kind = "phys" end
				end
				dmg = H.mitigate(me, raw_ab * (1.0 + s_amp), kind)
				resolved = true
			end
		end
		if not resolved then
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
	end

	local key = data.handle or ("p_" .. tostring(now) .. "_" .. tostring(speed))
	state.projs[key] = {
		source = src,
		cur_pos = src_pos,
		speed = speed,
		dmg = dmg,
		is_attack = data.isAttack == true,
		is_stun = is_stun_proj,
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
	if not data.ability then return end
	local vlen = data.velocity:Length2D()
	if vlen < 250 then return end
	local dist = (data.distance and data.distance > 0) and data.distance or 1400
	local key = data.handle or ("lp_" .. tostring(H.now()) .. "_" .. tostring(vlen))
	state.linear_projs[key] = {
		origin = data.origin,
		dir = Vector(data.velocity.x / vlen, data.velocity.y / vlen, 0),
		speed = vlen,
		dist = dist,
		radius = math.max(90, math.min(180, (data.fowRadius or 120) * 0.45)),
		created_at = H.now(),
		max_life = dist / vlen,
	}
end

function script.OnLinearProjectileDestroy(data)
	if data and data.handle then
		state.linear_projs[data.handle] = nil
	end
end

function script.OnModifierCreate(npc, mod)
	if (state.toggle_fsm ~= "watchdog_on" and state.toggle_fsm ~= "auto_on_wait") or not ui.enable:Get() then return end
	if not npc or not mod then return end
	local me = Heroes.GetLocal()
	if not me or not H.same_entity(npc, me) then return end
	local mn = Modifier.GetName and Modifier.GetName(mod)
	if mn and K.MOD_ARMLET_SET[mn] then
		state.toggle_fsm = nil
		H.dbg("Armlet MOD_CREATE #" .. tostring(state.toggle_attempt) .. " unlocked instantly!")
	end
end

function script.OnModifierDestroy(npc, mod)
	if state.toggle_fsm ~= "need_re_on" or not ui.enable:Get() then return end
	if not npc or not mod then return end
	local me = Heroes.GetLocal()
	if not me or not H.same_entity(npc, me) then return end
	local mn = Modifier.GetName and Modifier.GetName(mod)
	if mn and K.MOD_ARMLET_SET[mn] then
		H.dbg("Armlet MOD_DESTROY #" .. tostring(state.toggle_attempt) .. " dt=" .. string.format("%.3f", os.clock() - (state.toggle_off_clk or 0)))
		local armlet = H.get_armlet(me)
		if armlet then
			H.complete_re_on(me, armlet, false, H.now(), "MOD_DESTROY")
		end
	end
end

return script
