local M = {}

local LOG_TAIL = 400

local function notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = "PR checks → Claude" })
end

local function root()
  return vim.fs.root(0, ".git") or vim.uv.cwd()
end

---@param opts? { allow_fail?: boolean }
local function run(cmd, cb, opts)
  opts = opts or {}
  vim.system(cmd, { cwd = root(), text = true }, function(res)
    vim.schedule(function()
      if res.code ~= 0 and not opts.allow_fail then
        notify(vim.trim(res.stderr ~= "" and res.stderr or "gh failed"), vim.log.levels.ERROR)
        return
      end
      cb(vim.trim(res.stdout or ""))
    end)
  end)
end

---Run every command, then call cb with the outputs in the same order.
local function run_all(cmds, cb)
  local out, left = {}, #cmds
  for i, cmd in ipairs(cmds) do
    run(cmd, function(stdout)
      out[i] = stdout
      left = left - 1
      if left == 0 then
        cb(out)
      end
    end, { allow_fail = true })
  end
end

local FAILED = { fail = true, cancel = true }

local function label(check)
  local mark = FAILED[check.bucket] and "✗" or (check.bucket == "pass" and "✓" or "·")
  return table.concat({
    mark,
    check.workflow ~= "" and (check.workflow .. " /") or "",
    check.name,
    ("(%s)"):format(check.state),
  }, " ")
end

---GitHub Actions check links carry the run and job ids. Other status contexts do not.
local function ids_of(check)
  return check.link:match("/actions/runs/(%d+)/job/(%d+)")
end

---Strip the job column, the ANSI codes and the timestamp that `gh run view --log` prefixes.
local function readable(raw)
  local lines = {}
  local step
  for _, line in ipairs(vim.split(raw, "\n", { plain = true })) do
    line = line:gsub("\27%[[%d;]*m", ""):gsub("%^%[%[[%d;]*m", ""):gsub("\239\187\191", "")
    local parts = vim.split(line, "\t", { plain = true })
    local text = line
    if #parts >= 3 then
      if parts[2] ~= step then
        step = parts[2]
        lines[#lines + 1] = ""
        lines[#lines + 1] = ("--- step: %s ---"):format(step)
      end
      text = table.concat(vim.list_slice(parts, 3), "\t")
    end
    lines[#lines + 1] = (text:gsub("^%d%d%d%d%-%d%d%-%d%dT[%d:%.]+Z%s?", ""))
  end
  return lines
end

local function tail(lines)
  if #lines <= LOG_TAIL then
    return lines, false
  end
  return vim.list_slice(lines, #lines - LOG_TAIL + 1), true
end

---Write the failure to a markdown file so Claude receives the log verbatim.
local function scratch_file(pr, check, log, annotations, workflow_path)
  local dir = vim.fs.joinpath(vim.fn.stdpath("state"), "pr-checks")
  vim.fn.mkdir(dir, "p")
  local out = {
    ("# PR #%d failed check: %s"):format(pr, check.name),
    "",
    "## Instructions",
    "",
    "Do these steps in order. Do not edit any file yet.",
    "",
    "1. Read the log below. Name the command that failed and quote the error.",
    "2. Explain the failure in plain language. Say what broke and why.",
    "3. Read the code the error points at. Find the root cause.",
    "4. Describe the fix you propose. Then ask me if you must apply it. Wait for my answer.",
    "5. If the failure comes from the environment or from a flake, say so. Propose no code change.",
    "",
    ("- Workflow: %s"):format(check.workflow ~= "" and check.workflow or "(status check, no workflow)"),
    ("- Check: %s"):format(check.name),
    ("- State: %s"):format(check.state),
    ("- Link: %s"):format(check.link),
  }
  if workflow_path ~= "" then
    out[#out + 1] = ("- Workflow file: `%s`"):format(workflow_path)
  end
  if check.description ~= "" then
    out[#out + 1] = ("- Description: %s"):format(check.description)
  end
  out[#out + 1] = ""

  if #annotations > 0 then
    out[#out + 1] = "## Annotations"
    out[#out + 1] = ""
    for _, a in ipairs(annotations) do
      local where = a.path or "?"
      if a.start_line then
        where = ("%s:%d"):format(where, a.start_line)
      end
      out[#out + 1] = ("- **%s** `%s` — %s"):format(a.annotation_level or "note", where, vim.trim(a.message or ""))
    end
    out[#out + 1] = ""
  end

  out[#out + 1] = "## Failing log"
  out[#out + 1] = ""
  if #log == 0 then
    out[#out + 1] = "GitHub returned no log for this check. Open the link above."
  else
    local lines, cut = tail(log)
    if cut then
      out[#out + 1] = ("Last %d lines. Read the full log with `gh run view --job <id> --log`."):format(LOG_TAIL)
      out[#out + 1] = ""
    end
    out[#out + 1] = "```"
    vim.list_extend(out, lines)
    out[#out + 1] = "```"
  end

  local path = vim.fs.joinpath(dir, ("pr-%d-%s.md"):format(pr, vim.fn.sha256(check.link .. check.name):sub(1, 8)))
  vim.fn.writefile(out, path)
  return path
end

local function send(pr, check)
  local run_id, job_id = ids_of(check)
  if not job_id then
    local path = scratch_file(pr, check, {}, {}, "")
    require("claudecode").send_at_mention(path, nil, nil, "PR check failure")
    return
  end

  run({ "gh", "repo", "view", "--json", "nameWithOwner", "-q", ".nameWithOwner" }, function(nwo)
    notify(("fetching the log for %s…"):format(check.name))
    run_all({
      { "gh", "run", "view", "--job", job_id, "--log-failed" },
      { "gh", "api", ("repos/%s/check-runs/%s/annotations"):format(nwo, job_id) },
      { "gh", "api", ("repos/%s/actions/runs/%s"):format(nwo, run_id), "-q", ".path" },
    }, function(res)
      local raw, annotations = res[1], {}
      local ok, decoded = pcall(vim.json.decode, res[2])
      if ok and type(decoded) == "table" and not decoded.message then
        annotations = decoded
      end
      local function finish(log_text)
        local path = scratch_file(pr, check, readable(log_text), annotations, res[3])
        require("claudecode").send_at_mention(path, nil, nil, "PR check failure")
        vim.cmd.edit(vim.fn.fnameescape(path))
      end
      if raw ~= "" then
        finish(raw)
      else
        run({ "gh", "run", "view", "--job", job_id, "--log" }, finish, { allow_fail = true })
      end
    end)
  end)
end

---@param opts? { pr?: integer, all?: boolean }
function M.pick(opts)
  opts = opts or {}
  local function fetch(pr)
    run({
      "gh", "pr", "checks", tostring(pr),
      "--json", "name,state,bucket,link,workflow,description",
    }, function(json)
      local checks = vim.json.decode(json)
      if not opts.all then
        checks = vim.tbl_filter(function(c)
          return FAILED[c.bucket]
        end, checks)
      end
      if #checks == 0 then
        notify(("PR #%d has no %schecks"):format(pr, opts.all and "" or "failed "))
        return
      end
      table.sort(checks, function(a, b)
        if FAILED[a.bucket] ~= FAILED[b.bucket] then
          return FAILED[a.bucket]
        end
        return (a.workflow .. a.name) < (b.workflow .. b.name)
      end)
      vim.ui.select(checks, {
        prompt = ("PR #%d %schecks"):format(pr, opts.all and "" or "failed "),
        format_item = label,
      }, function(choice)
        if choice then
          send(pr, choice)
        end
      end)
    end, { allow_fail = true })
  end

  if opts.pr then
    fetch(opts.pr)
  else
    run({ "gh", "pr", "view", "--json", "number", "-q", ".number" }, function(n)
      fetch(tonumber(n))
    end)
  end
end

function M.setup()
  vim.api.nvim_create_user_command("PrChecks", function(cmd)
    M.pick({ pr = tonumber(cmd.args ~= "" and cmd.args or nil), all = cmd.bang })
  end, { nargs = "?", bang = true, desc = "PR failed checks → Claude" })
end

return M
