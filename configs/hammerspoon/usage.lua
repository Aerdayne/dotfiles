local M = {}

local HOME = os.getenv("HOME")
local CACHE = os.getenv("XDG_CACHE_HOME") or HOME .. "/.cache"
local ICONS = HOME .. "/.hammerspoon/usage-icons/"
local STATUSLINE = HOME .. "/.claude/statusline.sh"
local CODEX = HOME .. "/.local/bin/codex"
local AMP = HOME .. "/.local/bin/amp"
local PATH = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
local REFRESH_SECONDS = { claude = 180, codex = 120, amp = 300 }
local TICK_SECONDS = 10
local PAYING_SECONDS = 900
local SIGNED_OUT_SECONDS = 1800
local WARNING, CRITICAL = 75, 90
local TOOLS = { "claude", "codex", "amp" }
local NAMES = { claude = "Claude", codex = "Codex", amp = "Amp" }
local PAGES = {
    claude = "https://claude.ai/settings/usage",
    codex = "https://chatgpt.com/settings/usage",
    amp = "https://ampcode.com/settings",
}
local REGULAR, BOLD = ".AppleSystemUIFont", ".AppleSystemUIFontBold"
local AMBER, RED = { hex = "#FF9F0A" }, { hex = "#FF453A" }
local ROW_WIDTH = 310
local BAR_X, BAR_WIDTH, PERCENT_X, RESET_X, SPAN_X = 96, 86, 184, 232, 188

local accounts = {}

local function now() return os.time() end

local function readJSON(path)
    local modified = hs.fs.attributes(path, "modification")
    if not modified then return nil end
    local ok, value = pcall(hs.json.read, path)
    if not ok or type(value) ~= "table" then
        print("usage: can't read " .. path)
        return nil
    end
    return value, math.floor(modified)
end

local function isoTime(text)
    if type(text) ~= "string" then return text end
    local y, mo, d, h, mi, s = text:match("^(%d+)-(%d+)-(%d+)T(%d+):(%d+):(%d+)")
    if not y then return nil end
    y, mo, d = tonumber(y), tonumber(mo), tonumber(d)
    local year = mo <= 2 and y - 1 or y
    local era = math.floor(year / 400)
    local yearOfEra = year - era * 400
    local dayOfYear = math.floor((153 * ((mo + 9) % 12) + 2) / 5) + d - 1
    local dayOfEra = yearOfEra * 365 + math.floor(yearOfEra / 4) - math.floor(yearOfEra / 100) + dayOfYear
    local seconds = (era * 146097 + dayOfEra - 719468) * 86400 + tonumber(h) * 3600 + tonumber(mi) * 60 + tonumber(s)
    local sign, offsetHours, offsetMinutes = text:match("([+-])(%d%d):?(%d%d)$")
    if sign then
        local offset = tonumber(offsetHours) * 3600 + tonumber(offsetMinutes) * 60
        seconds = sign == "+" and seconds - offset or seconds + offset
    end
    return seconds
end

local function minute(t) return math.floor((t + 30) / 60) * 60 end
local function day(t) return tostring(tonumber(os.date("%d", t))) .. os.date(" %b", t) end

local function when(t)
    local rounded = minute(t)
    if os.date("%Y%m%d", rounded) == os.date("%Y%m%d", now()) then return os.date("%H:%M", rounded) end
    if math.abs(rounded - now()) < 6 * 86400 then return os.date("%a %H:%M", rounded) end
    return day(rounded)
end

local function ago(t)
    local seconds = math.max(0, now() - t)
    if seconds < 60 then return seconds .. " s ago" end
    if seconds < 3600 then return math.floor(seconds / 60) .. " min ago" end
    return "at " .. when(t)
end

local function grouped(number)
    local whole = tostring(math.floor(number + 0.5))
    return (whole:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

local SYMBOLS = { USD = "$", EUR = "€", GBP = "£" }

local function money(amount, currency, cents)
    local symbol = SYMBOLS[currency] or (currency .. " ")
    return symbol .. (cents and string.format("%.2f", amount) or grouped(amount))
end

local function windowLabel(minutes)
    if minutes == 10080 then return "Week" end
    if minutes % 1440 == 0 then return (minutes // 1440) .. "-day" end
    if minutes % 60 == 0 then return (minutes // 60) .. "-hour" end
    return minutes .. "-minute"
end

local function severity(percent)
    if not percent then return nil end
    if percent >= CRITICAL then return "critical" end
    if percent >= WARNING then return "warning" end
    return nil
end

local function title(account)
    return NAMES[account.tool] .. (account.name and (" · " .. account.name) or "")
end

local function environment(extra)
    local variables = { HOME = HOME, USER = os.getenv("USER"), PATH = PATH, LANG = "en_US.UTF-8",
        TMPDIR = os.getenv("TMPDIR"), XDG_CACHE_HOME = os.getenv("XDG_CACHE_HOME") }
    for key, value in pairs(extra or {}) do variables[key] = value end
    return variables
end

local function finishRows(rows)
    for _, row in ipairs(rows) do
        if row.resetsAt and row.resetsAt <= now() then
            row.percent = nil
            row.text = "reset at " .. when(row.resetsAt)
            row.resetsAt = nil
        elseif row.resetsAt and row.window then
            row.pace = math.max(0, math.min(1, 1 - (row.resetsAt - now()) / row.window))
        end
    end
    return rows
end

local function barText(row)
    if not row then return nil end
    if not row.percent then return "–" end
    return math.floor(row.percent + 0.5) .. "%"
end

local CLAUDE_KINDS = { session = "5-hour", weekly_all = "Week" }
local CLAUDE_LIVE = { session = "five_hour", weekly_all = "seven_day" }
local CLAUDE_WINDOWS = { session = 5 * 3600, weekly_all = 7 * 86400, weekly_scoped = 7 * 86400 }
local CLAUDE_ORGANIZATIONS = { claude_team = "Team", claude_enterprise = "Enterprise", claude_max = "Max", claude_pro = "Pro" }

local function claudePlan(account)
    local file = account.name and (account.home .. "/.claude.json") or (HOME .. "/.claude.json")
    local settings = readJSON(file)
    local oauth = settings and settings.oauthAccount
    if not oauth then return nil end
    local organization = CLAUDE_ORGANIZATIONS[oauth.organizationType or ""]
    local tier = (oauth.userRateLimitTier or oauth.organizationRateLimitTier or ""):match("max_(%d+x)")
    tier = tier and ("Max " .. tier)
    if organization and tier and organization ~= "Max" then return organization .. " · " .. tier end
    return tier or organization
end

local function claudeModel(account)
    local usage, usageTime = readJSON(account.cache .. "/usage.json")
    local live, liveTime = readJSON(account.cache .. "/live.json")
    local state = readJSON(account.cache .. "/state.json")
    local rows, byKind, problem = {}, {}, nil

    if usage then
        if type(usage.limits) ~= "table" then
            problem = { text = "Anthropic's usage answer has no limits list." }
        else
            for _, limit in ipairs(usage.limits) do
                local model = type(limit.scope) == "table" and type(limit.scope.model) == "table" and limit.scope.model.display_name
                local label = CLAUDE_KINDS[limit.kind] or (model and (model .. " week"))
                if label then
                    local row = { label = label, percent = limit.percent, resetsAt = isoTime(limit.resets_at), window = CLAUDE_WINDOWS[limit.kind] }
                    rows[#rows + 1] = row
                    byKind[limit.kind] = row
                end
            end
        end
    end

    if live then
        for index, kind in ipairs({ "session", "weekly_all" }) do
            local value = live[CLAUDE_LIVE[kind]]
            if type(value) == "table" and value.used_percentage and not (value.resets_at and value.resets_at <= now()) then
                local row = byKind[kind]
                if not row then
                    row = { label = CLAUDE_KINDS[kind], window = CLAUDE_WINDOWS[kind] }
                    table.insert(rows, math.min(index, #rows + 1), row)
                    byKind[kind] = row
                end
                local sameWindow = not row.resetsAt or row.resetsAt == value.resets_at
                local laterWindow = row.resetsAt and value.resets_at and value.resets_at > row.resetsAt
                if (sameWindow and value.used_percentage >= (row.percent or 0)) or laterWindow then
                    row.percent, row.resetsAt = value.used_percentage, value.resets_at
                end
            end
        end
    end

    local banked = usage and usage.cedar_ember
    if type(banked) == "table" then
        if type(banked.grants) ~= "table" then
            problem = { text = "Anthropic's reset answer has no grants list." }
        else
            local left, first = 0, nil
            for _, grant in ipairs(banked.grants) do
                if math.type(grant.resets_left) == nil then
                    problem = { text = "Anthropic's reset answer has a grant with no count." }
                elseif grant.resets_left > 0 then
                    left = left + grant.resets_left
                    local ends = isoTime(grant.ends_at)
                    if ends then first = math.min(first or ends, ends) end
                end
            end
            if left > 0 then
                rows[#rows + 1] = { label = "Banked resets",
                    text = string.format("%d", left) .. (first and (" · first expires " .. when(first)) or "") }
            end
        end
    end

    local spend = usage and usage.spend
    local paying
    if type(spend) == "table" and spend.enabled and type(spend.used) == "table" and type(spend.limit) == "table" then
        if type(spend.used.exponent) ~= "number" or type(spend.limit.exponent) ~= "number" then
            problem = { text = "Anthropic's extra usage answer has no exponent." }
        else
            local used = spend.used.amount_minor / 10 ^ spend.used.exponent
            if usageTime ~= account.spendTime then
                if account.spendUsed and used > account.spendUsed then
                    if account.paying and usageTime - account.paying.last <= PAYING_SECONDS then
                        account.paying.last = usageTime
                    else
                        account.paying = { since = usageTime, from = account.spendUsed, last = usageTime }
                    end
                elseif account.spendUsed and used < account.spendUsed then
                    account.paying = nil
                end
                account.spendUsed, account.spendTime = used, usageTime
            end
            if account.paying and now() - account.paying.last <= PAYING_SECONDS then
                paying = { since = account.paying.since, amount = money(used - account.paying.from, spend.used.currency, true),
                    symbol = SYMBOLS[spend.used.currency] or spend.used.currency }
            end
            rows[#rows + 1] = {
                label = "Extra usage", percent = spend.percent, kind = "spend", paying = paying ~= nil,
                text = money(used, spend.used.currency) .. " / "
                    .. money(spend.limit.amount_minor / 10 ^ spend.limit.exponent, spend.limit.currency),
            }
        end
    end

    local updated = math.max(usageTime or 0, liveTime or 0)
    if updated == 0 then updated = nil end
    local signedOut = false
    if state and state.checked_at and state.checked_at >= (updated or 0) then
        local result = state.result
        if result == "signed-out" then
            signedOut = true
            problem = { text = "Not signed in. Run claude, then /login.", signIn = true }
        elseif result == "expired" then
            problem = { text = "Sign-in expired " .. when(state.expires_at) .. ". Open Claude Code to renew.", signIn = true }
        elseif result == "rejected" then
            problem = { text = "Sign-in refused. Sign in again in Claude Code.", signIn = true }
        elseif result == "rate-limited" then
            problem = { text = "Anthropic asked to wait (HTTP 429) at " .. when(state.checked_at) .. "." }
        elseif result == "offline" then
            problem = { text = "No connection to Anthropic at " .. when(state.checked_at) .. "." }
        elseif result == "no-claude" then
            problem = { text = "Can't read Claude Code's version from ~/.local/bin/claude." }
        elseif result == "error" then
            problem = { text = "Usage request failed (HTTP " .. tostring(state.http) .. ") at " .. when(state.checked_at) .. "." }
        end
    end

    finishRows(rows)
    return { rows = rows, updated = updated, problem = problem, plan = account.plan, paying = paying, signedOut = signedOut }
end

local function refreshClaude(account, force)
    if force then
        os.remove(account.cache .. "/attempt")
        os.remove(account.cache .. "/failed")
    end
    local task = hs.task.new(STATUSLINE, function(code, _, errors)
        if code ~= 0 then print("usage: statusline.sh --refresh-usage exited with " .. code .. ": " .. (errors or "")) end
        M.render()
    end, { "--refresh-usage" })
    task:setEnvironment(environment(account.name and { CLAUDE_CONFIG_DIR = account.home } or nil))
    task:start()
    account.plan = claudePlan(account)
end

local CODEX_PLANS = {
    free = "Free", go = "Go", plus = "Plus", pro = "Pro", prolite = "Pro Lite", promax = "Pro Max", team = "Team",
    business = "Business", self_serve_business_prolite = "Business", self_serve_business_usage_based = "Business",
    enterprise = "Enterprise", edu = "Edu",
}

local CODEX_REQUESTS = table.concat({
    '{"id":1,"method":"initialize","params":{"clientInfo":{"name":"hammerspoon-usage","version":"1"}}}',
    '{"method":"initialized"}',
    '{"id":2,"method":"account/read","params":{}}',
    '{"id":3,"method":"account/rateLimits/read"}',
}, "\n") .. "\n"

local function codexWindows(rows, snapshot, prefix)
    for _, key in ipairs({ "primary", "secondary" }) do
        local window = snapshot[key]
        if type(window) == "table" and window.usedPercent then
            local minutes = window.windowDurationMins
            local label = minutes and windowLabel(minutes) or "Limit"
            rows[#rows + 1] = { label = prefix and (prefix .. " " .. label:lower()) or label, percent = window.usedPercent,
                resetsAt = window.resetsAt, minutes = minutes, window = minutes and minutes * 60 }
        end
    end
end

local function codexModel(account)
    local result = account.result or {}
    local rows, problem, plan = {}, nil, nil
    local limits = result.limits and result.limits.rateLimits
    if type(limits) == "table" then
        codexWindows(rows, limits)
        table.sort(rows, function(a, b) return (a.minutes or math.huge) < (b.minutes or math.huge) end)
        for id, snapshot in pairs(result.limits.rateLimitsByLimitId or {}) do
            if id ~= limits.limitId and type(snapshot) == "table" then codexWindows(rows, snapshot, snapshot.limitName or id) end
        end
        local banked = result.limits.rateLimitResetCredits
        if type(banked) == "table" then
            if math.type(banked.availableCount) == nil then
                problem = { text = "Codex's reset credit answer has no count." }
            elseif banked.availableCount > 0 then
                local first
                for _, credit in ipairs(type(banked.credits) == "table" and banked.credits or {}) do
                    if credit.status == "available" and type(credit.expiresAt) == "number" then
                        first = math.min(first or credit.expiresAt, credit.expiresAt)
                    end
                end
                rows[#rows + 1] = { label = "Banked resets",
                    text = string.format("%d", banked.availableCount) .. (first and (" · first expires " .. when(first)) or "") }
            end
        end
        local credits = limits.credits
        if type(credits) == "table" and credits.hasCredits then
            rows[#rows + 1] = { label = "Credits", text = credits.unlimited and "Unlimited" or tostring(credits.balance) }
        end
    end
    local signedIn = result.account and result.account.account
    if signedIn then plan = CODEX_PLANS[signedIn.planType or ""] or signedIn.planType end
    local signedOut = result.account ~= nil and not signedIn and result.account.requiresOpenaiAuth == true
    if signedOut then
        problem = { text = "Not signed in. Run codex login.", signIn = true }
    elseif result.error then
        problem = { text = result.error }
    end
    finishRows(rows)
    return { rows = rows, updated = account.updated, problem = problem, plan = plan, signedOut = signedOut }
end

local function refreshCodex(account)
    if account.task and account.task:isRunning() then return end
    local buffer, finished, results = "", false, {}
    local timeout
    local function finish(failure)
        if finished then return end
        finished = true
        if timeout then timeout:stop() end
        if account.task and account.task:isRunning() then account.task:terminate() end
        local previous = account.result or {}
        if results.limits then
            account.result = { account = results.account, limits = results.limits }
            account.updated = now()
        else
            account.result = { account = results.account or previous.account, limits = previous.limits,
                error = failure or results.error or "Codex gave no rate limits." }
            print("usage: codex: " .. account.result.error)
        end
        M.render()
    end
    account.task = hs.task.new(CODEX, function(code)
        finish("codex app-server exited with " .. code .. " before answering.")
    end, function(_, output)
        buffer = buffer .. (output or "")
        for line in buffer:gmatch("([^\n]*)\n") do
            local ok, message = pcall(hs.json.decode, line)
            if ok and type(message) == "table" then
                if message.id == 2 then results.account = message.result or {} end
                if message.id == 3 then
                    results.limits = message.result
                    results.error = message.error and message.error.message
                end
            end
        end
        buffer = buffer:match("[^\n]*$")
        if results.account and (results.limits or results.error) then finish() end
        return true
    end, { "app-server", "-c", "features.memories=false" })
    account.task:setEnvironment(environment(account.name and { CODEX_HOME = account.home } or nil))
    account.task:start()
    account.task:setInput(CODEX_REQUESTS)
    timeout = hs.timer.doAfter(30, function() finish("codex app-server gave no answer within 30 s.") end)
end

local function ampParse(output)
    local text = output:gsub("%*%*", "")
    local parsed = { workspaces = {} }
    local plan, left, limit, rest = text:match("Amp ([^\n]-) Tier: agent usage %$([%d.,]+) of %$([%d.,]+) remaining([^\n]*)")
    if plan then
        local starts, renews = rest:match("period (%d+%-%d+%-%d+) to (%d+%-%d+%-%d+)")
        parsed.tier = { plan = plan, left = left, limit = limit, starts = starts, renews = renews }
    end
    parsed.free = text:match("Amp Free: (%d+)%% remaining")
    parsed.credits = text:match("Individual credits: (%-?%$[%d.,]+) remaining")
    for name, amount in text:gmatch("Workspace ([^\n:]+): (%-?%$[%d.,]+) remaining") do
        parsed.workspaces[#parsed.workspaces + 1] = { name = name, amount = amount }
    end
    if not (parsed.tier or parsed.free or parsed.credits) then return nil end
    return parsed
end

local function number(text) return tonumber((text:gsub(",", ""))) end
local function signed(amount) return (amount:gsub("^%-", "−")) end

local function localDay(text)
    local year, month, date = text:match("^(%d+)-(%d+)-(%d+)$")
    return os.time({ year = tonumber(year), month = tonumber(month), day = tonumber(date), hour = 0 })
end

local function ampModel(account)
    local result = account.result or {}
    local parsed, rows, note = result.parsed, {}, nil
    if parsed then
        local tier = parsed.tier
        if tier then
            local left, limit = number(tier.left), number(tier.limit)
            rows[#rows + 1] = { label = "Allowance", percent = limit > 0 and (limit - left) / limit * 100 or nil,
                text = "$" .. tier.left .. " of $" .. tier.limit:gsub("%.00$", "") .. " left" }
            if tier.starts then
                local starts, renews = localDay(tier.starts), localDay(tier.renews)
                rows[#rows].pace = math.max(0, math.min(1, (now() - starts) / (renews - starts)))
                note = "Renews " .. day(renews)
            end
        end
        if parsed.free then
            rows[#rows + 1] = { label = "Amp Free", percent = 100 - tonumber(parsed.free), text = parsed.free .. "% left today" }
        end
        if parsed.credits then
            rows[#rows + 1] = { label = "Credits", text = signed(parsed.credits) }
        end
        for _, workspace in ipairs(parsed.workspaces) do
            rows[#rows + 1] = { label = "Workspace", text = signed(workspace.amount) }
        end
    end
    local problem = result.error and { text = result.error } or nil
    return { rows = rows, updated = account.updated, problem = problem, plan = parsed and parsed.tier and parsed.tier.plan, note = note,
        signedOut = result.signedOut == true }
end

local function refreshAmp(account)
    if account.task and account.task:isRunning() then return end
    account.task = hs.task.new(AMP, function(code, output, errors)
        local parsed = code == 0 and ampParse(output or "") or nil
        if parsed then
            account.result = { parsed = parsed }
            account.updated = now()
        else
            local message = ((errors or "") ~= "" and errors or output or ""):match("[^\n]+") or ""
            account.result = account.result or {}
            account.result.error = code == 0 and "Can't read amp usage output." or ("amp usage failed: " .. message:sub(1, 80))
            account.result.signedOut = message:find("amp login", 1, true) ~= nil
            print("usage: amp: " .. account.result.error)
        end
        M.render()
    end, { "usage" })
    account.task:setEnvironment(environment())
    account.task:start()
end

local icons = {}
local function icon(tool)
    icons[tool] = icons[tool] or hs.image.imageFromPath(ICONS .. tool .. ".svg")
    if not icons[tool] then error("usage: missing icon " .. ICONS .. tool .. ".svg") end
    return icons[tool]
end

local function styled(text, size, color, bold, alignment)
    return hs.styledtext.new(text, { font = { name = bold and BOLD or REGULAR, size = size }, color = color,
        paragraphStyle = { alignment = alignment or "left", lineBreak = "clip" } })
end

local function snapshot(width, height, elements)
    local canvas = hs.canvas.new({ x = 0, y = 0, w = width, h = height })
    canvas:replaceElements(elements)
    local image = canvas:imageFromCanvas()
    canvas:delete()
    return image
end

local function worst(model)
    local level
    for _, row in ipairs(model.rows) do
        if row.kind ~= "spend" then
            local current = severity(row.percent)
            if current == "critical" then return "critical" end
            level = level or current
        end
    end
    return level
end

local function isStale(account, model)
    return model.updated ~= nil and now() - model.updated > 2 * REFRESH_SECONDS[account.tool] + 30
end

local function highest(model)
    local value
    for _, row in ipairs(model.rows) do
        if row.kind ~= "spend" and row.percent then value = math.max(value or 0, row.percent) end
    end
    return value
end

local function group(account, model, x, colorful)
    local level = worst(model)
    local dim = model.problem ~= nil or isStale(account, model)
    local paying = model.paying ~= nil and not dim
    local neutral = { white = (colorful and hs.host.interfaceStyle() == "Dark") and 1 or 0 }
    local color = (not dim and level) and (level == "critical" and RED or AMBER) or neutral
    local alpha = dim and 0.4 or 1
    local ink = { hex = color.hex, white = color.white, alpha = alpha }
    local signIn = model.problem and model.problem.signIn
    local elements = {
        { type = "image", image = icon(account.tool), frame = { x = x, y = 1.5, w = 14, h = 14 }, imageAlpha = alpha },
        { type = "rectangle", action = "fill", frame = { x = x, y = 1.5, w = 14, h = 14 }, compositeRule = "sourceAtop",
            fillColor = { hex = color.hex, white = color.white, alpha = 1 } },
        { type = "rectangle", action = "fill", frame = { x = x, y = 18, w = 14, h = 2.4 },
            fillColor = { hex = color.hex, white = color.white, alpha = 0.3 * alpha }, roundedRectRadii = { xRadius = 1.2, yRadius = 1.2 } },
    }
    if signIn then
        elements[#elements + 1] = { type = "segments", action = "stroke", strokeWidth = 3.5, compositeRule = "destinationOut",
            strokeColor = { white = 0, alpha = 1 }, coordinates = { { x = x, y = 16 }, { x = x + 14, y = 1 } } }
        elements[#elements + 1] = { type = "segments", action = "stroke", strokeWidth = 1.4, strokeCapStyle = "round",
            strokeColor = ink, coordinates = { { x = x + 0.5, y = 15.5 }, { x = x + 13.5, y = 1.5 } } }
    end
    local percent = highest(model)
    if percent then
        elements[#elements + 1] = { type = "rectangle", action = "fill",
            frame = { x = x, y = 18, w = math.max(2.4, 14 * math.min(percent, 100) / 100), h = 2.4 },
            fillColor = ink, roundedRectRadii = { xRadius = 1.2, yRadius = 1.2 } }
    end
    local total = 14
    if paying then
        local mark = styled(model.paying.symbol, 11, RED, true)
        local width = hs.drawing.getTextDrawingSize(mark).w
        elements[#elements + 1] = { type = "text", text = mark, frame = { x = x + total + 1, y = 1, w = width + 2, h = 15 } }
        total = total + 1 + width
    end
    if dim and not signIn then
        local center = x + total + 6
        elements[#elements + 1] = { type = "circle", action = "stroke", center = { x = center, y = 8.5 }, radius = 3.6, strokeColor = ink, strokeWidth = 1.1 }
        elements[#elements + 1] = { type = "segments", action = "stroke", strokeColor = ink, strokeWidth = 1,
            coordinates = { { x = center, y = 6.3 }, { x = center, y = 8.5 }, { x = center + 1.6, y = 9.3 } } }
        total = total + 10
    end
    return elements, total, (not dim and level ~= nil) or paying
end

local function menuBarImage(shown)
    local colorful = false
    for _, account in ipairs(shown) do
        local _, _, alarming = group(account, account.model, 0, false)
        colorful = colorful or alarming
    end
    local elements, x = {}, 0
    for index, account in ipairs(shown) do
        if index > 1 then x = x + 6 end
        local parts, width = group(account, account.model, x, colorful)
        for _, element in ipairs(parts) do elements[#elements + 1] = element end
        x = x + width
    end
    return snapshot(math.ceil(x), 22, elements), not colorful
end

local function palette()
    if hs.host.interfaceStyle() == "Dark" then
        return { text = { white = 1, alpha = 0.88 }, muted = { white = 1, alpha = 0.5 }, dim = { white = 1, alpha = 0.3 },
            track = { white = 1, alpha = 0.14 }, fill = { white = 1, alpha = 0.85 }, amber = AMBER, red = RED }
    end
    return { text = { white = 0, alpha = 0.85 }, muted = { white = 0, alpha = 0.5 }, dim = { white = 0, alpha = 0.3 },
        track = { white = 0, alpha = 0.1 }, fill = { white = 0, alpha = 0.75 }, amber = { hex = "#C77700" }, red = { hex = "#D70015" } }
end

local function headerImage(colors, name, plan)
    return snapshot(ROW_WIDTH, 22, {
        { type = "text", frame = { x = 0, y = 3, w = 160, h = 18 }, text = styled(name, 13, colors.text, true) },
        { type = "text", frame = { x = ROW_WIDTH - 170, y = 5, w = 170, h = 16 }, text = styled(plan or "", 11, colors.muted, false, "right") },
    })
end

local function rowImage(colors, row, dim)
    local level = severity(row.percent)
    local accent = dim and colors.dim or ((level == "critical" or row.paying) and colors.red) or (level == "warning" and colors.amber) or nil
    local elements = { { type = "text", frame = { x = 0, y = 3, w = BAR_X - 4, h = 18 }, text = styled(row.label, 13, dim and colors.dim or colors.text) } }
    if row.percent or row.resetsAt or row.kind == "spend" or row.text and row.text:match("^reset") then
        elements[#elements + 1] = { type = "rectangle", action = "fill", frame = { x = BAR_X, y = 9, w = BAR_WIDTH, h = 5 },
            fillColor = colors.track, roundedRectRadii = { xRadius = 2.5, yRadius = 2.5 } }
        if row.percent then
            elements[#elements + 1] = { type = "rectangle", action = "fill",
                frame = { x = BAR_X, y = 9, w = math.max(5, BAR_WIDTH * math.min(row.percent, 100) / 100), h = 5 },
                fillColor = accent or colors.fill, roundedRectRadii = { xRadius = 2.5, yRadius = 2.5 } }
        end
        if row.pace then
            local tick = BAR_X + BAR_WIDTH * row.pace
            elements[#elements + 1] = { type = "segments", action = "stroke", strokeWidth = 3, compositeRule = "destinationOut",
                strokeColor = { white = 0, alpha = 1 }, coordinates = { { x = tick, y = 8 }, { x = tick, y = 15 } } }
            elements[#elements + 1] = { type = "segments", action = "stroke", strokeWidth = 1.2,
                strokeColor = dim and colors.dim or colors.muted, coordinates = { { x = tick, y = 5.5 }, { x = tick, y = 17.5 } } }
        end
    end
    local right = dim and colors.dim or colors.muted
    if row.percent and row.resetsAt then
        elements[#elements + 1] = { type = "text", frame = { x = PERCENT_X, y = 3, w = RESET_X - PERCENT_X, h = 18 },
            text = styled(barText(row), 13, accent or right, false, "right") }
        elements[#elements + 1] = { type = "text", frame = { x = RESET_X, y = 3, w = ROW_WIDTH - RESET_X, h = 18 },
            text = styled(when(row.resetsAt), 13, right, false, "right") }
    else
        local x = (row.percent or row.text and row.text:match("^reset")) and SPAN_X or BAR_X
        elements[#elements + 1] = { type = "text", frame = { x = x, y = 3, w = ROW_WIDTH - x, h = 18 },
            text = styled(row.text or barText(row) or "", 13, row.kind == "spend" and accent or right, false, "right") }
    end
    return snapshot(ROW_WIDTH, 22, elements)
end

local function noteImage(colors, text, color)
    return snapshot(ROW_WIDTH, 18, { { type = "text", frame = { x = 0, y = 2, w = ROW_WIDTH, h = 16 }, text = styled(text, 11, color or colors.muted) } })
end

local function modelFor(account)
    if account.tool == "claude" then return claudeModel(account) end
    if account.tool == "codex" then return codexModel(account) end
    return ampModel(account)
end

local function discover()
    local found = {}
    for name in hs.fs.dir(HOME) do
        for _, tool in ipairs({ "claude", "codex" }) do
            local prefix = "." .. tool
            local binary = tool == "claude" and STATUSLINE or CODEX
            if (name == prefix or name:sub(1, #prefix + 1) == prefix .. "-")
                and hs.fs.attributes(HOME .. "/" .. name, "mode") == "directory" and hs.fs.attributes(binary) then
                local accountName = name ~= prefix and name:sub(#prefix + 2) or nil
                local home = HOME .. "/" .. name
                local account = { tool = tool, name = accountName, home = home, key = name }
                if tool == "claude" then
                    account.cache = CACHE .. "/claude-statusline" .. (accountName and ("-" .. hs.hash.SHA256(home):sub(1, 8)) or "")
                end
                found[#found + 1] = account
            end
        end
    end
    if hs.fs.attributes(AMP) then found[#found + 1] = { tool = "amp", key = "amp" } end
    local order = { claude = 1, codex = 2, amp = 3 }
    table.sort(found, function(a, b)
        if a.tool ~= b.tool then return order[a.tool] < order[b.tool] end
        return (a.name or "") < (b.name or "")
    end)
    return found
end

local function buildMenu()
    local colors = palette()
    local menu = {}
    local hidden = {}
    for _, account in ipairs(accounts) do
        local model = account.model or modelFor(account)
        if model.signedOut then
            hidden[#hidden + 1] = title(account)
        else
            local open = function() hs.urlevent.openURL(PAGES[account.tool]) end
            local dim = model.problem ~= nil or isStale(account, model)
            menu[#menu + 1] = { title = "", image = headerImage(colors, title(account), model.plan), fn = open }
            if model.problem then
                menu[#menu + 1] = { title = "", image = noteImage(colors, model.problem.text, colors.amber), fn = open }
            end
            for _, row in ipairs(model.rows) do
                menu[#menu + 1] = { title = "", image = rowImage(colors, row, dim), fn = open }
            end
            local status
            if model.paying and not dim then
                status = "Paying from extra usage since " .. when(model.paying.since) .. ": +" .. model.paying.amount
            elseif not model.updated then
                status = model.problem and "No numbers yet" or "Waiting for the first reading"
            elseif dim then
                status = "Numbers from " .. when(model.updated)
            else
                status = "Updated " .. ago(model.updated)
            end
            if model.note then status = model.note .. " · " .. status:sub(1, 1):lower() .. status:sub(2) end
            menu[#menu + 1] = { title = "", image = noteImage(colors, status, (model.paying and not dim) and colors.red or nil), fn = open }
            menu[#menu + 1] = { title = "-" }
        end
    end
    if #hidden > 0 then
        menu[#menu + 1] = { title = "", image = noteImage(colors, "Not signed in on this Mac: " .. table.concat(hidden, ", ")) }
    end
    menu[#menu + 1] = { title = "Refresh now", fn = function() M.refresh(true) end }
    return menu
end

function M.render()
    if not M.item then return end
    local shown, signature = {}, { hs.host.interfaceStyle() or "Light" }
    for _, account in ipairs(accounts) do
        account.model = modelFor(account)
        local model = account.model
        if not model.signedOut then
            shown[#shown + 1] = account
            local percent = highest(model)
            signature[#signature + 1] = table.concat({ account.key, tostring(percent and math.floor(percent)), tostring(model.problem and model.problem.signIn),
                tostring(model.problem ~= nil or isStale(account, model)), tostring(worst(model)), tostring(model.paying and model.paying.symbol) }, ",")
        end
    end
    if #shown == 0 then
        if M.item:isInMenuBar() then M.item:removeFromMenuBar() end
        M.signature = nil
        return
    end
    if not M.item:isInMenuBar() then M.item:returnToMenuBar() end
    signature = table.concat(signature, "|")
    if signature ~= M.signature then
        local image, template = menuBarImage(shown)
        M.item:setIcon(image, template)
        M.signature = signature
    end
end

local function refreshTool(tool, force)
    for _, account in ipairs(accounts) do
        local resting = not force and account.model and account.model.signedOut and now() - (account.checkedAt or 0) < SIGNED_OUT_SECONDS
        if account.tool == tool and not resting then
            account.checkedAt = now()
            if tool == "claude" then refreshClaude(account, force)
            elseif tool == "codex" then refreshCodex(account)
            else refreshAmp(account) end
        end
    end
end

local function sync()
    local found = discover()
    local known = {}
    for _, account in ipairs(accounts) do known[account.key] = account end
    local current = {}
    for _, account in ipairs(found) do current[#current + 1] = known[account.key] or account end
    accounts = current
    if not M.item then
        M.item = hs.menubar.new(true, "usage")
        M.item:setMenu(buildMenu)
    end
end

function M.refresh(force)
    sync()
    for _, tool in ipairs(TOOLS) do refreshTool(tool, force) end
    M.render()
end

function M.start()
    M.refresh(false)
    M.timers = {}
    for _, tool in ipairs(TOOLS) do
        M.timers[#M.timers + 1] = hs.timer.doEvery(REFRESH_SECONDS[tool], function()
            sync()
            refreshTool(tool, false)
        end)
    end
    M.timers[#M.timers + 1] = hs.timer.doEvery(TICK_SECONDS, M.render)
    M.wake = hs.caffeinate.watcher.new(function(event)
        if event == hs.caffeinate.watcher.systemDidWake then M.wakeTimer = hs.timer.doAfter(10, function() M.refresh(false) end) end
    end)
    M.wake:start()
end

return M
