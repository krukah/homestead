local M = {}

local function notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = "Worktree" })
end

local function parse(stdout)
  local trees, cur = {}, nil
  for _, line in ipairs(vim.split(stdout, "\n", { plain = true })) do
    local path = line:match("^worktree (.+)$")
    local branch = line:match("^branch refs/heads/(.+)$")
    if path then
      cur = { path = path, branch = "(detached)" }
      trees[#trees + 1] = cur
    elseif branch and cur then
      cur.branch = branch
    end
  end
  return trees
end

local function modified_buffer()
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(b) and vim.bo[b].modified and vim.bo[b].buftype == "" then
      return vim.api.nvim_buf_get_name(b)
    end
  end
end

local function wipe_under(dir)
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    local name = vim.api.nvim_buf_get_name(b)
    if name:sub(1, #dir + 1) == dir .. "/" then
      pcall(vim.api.nvim_buf_delete, b, { force = true })
    end
  end
end

local function switch(target)
  local dirty = modified_buffer()
  if dirty then
    notify("Save or discard first: " .. dirty, vim.log.levels.ERROR)
    return
  end

  local old = vim.uv.cwd()
  if target == old then
    notify("Already in " .. target)
    return
  end

  local current = vim.api.nvim_buf_get_name(0)
  local rel = current:sub(1, #old + 1) == old .. "/" and current:sub(#old + 2) or nil

  vim.cmd.cd(vim.fn.fnameescape(target))

  wipe_under(old)

  local dest = rel and vim.fs.joinpath(target, rel)
  vim.cmd.edit(vim.fn.fnameescape(dest and vim.uv.fs_stat(dest) and dest or target))

  pcall(vim.cmd, "LspRestart")
  -- The lock file records cwd at startup, so the bridge must re-register.
  pcall(vim.cmd, "ClaudeCodeStop")
  vim.defer_fn(function()
    pcall(vim.cmd, "ClaudeCodeStart")
    -- Language servers re-index on restart and can resurrect old-root buffers.
    wipe_under(old)
    notify("Switched to " .. vim.fn.fnamemodify(target, ":t") .. " — run /ide in Claude to reconnect")
  end, 300)
end

function M.pick()
  vim.system({ "git", "worktree", "list", "--porcelain" }, { text = true, cwd = vim.uv.cwd() }, function(res)
    vim.schedule(function()
      if res.code ~= 0 then
        notify(vim.trim(res.stderr), vim.log.levels.ERROR)
        return
      end
      local trees = parse(res.stdout)
      local here = vim.uv.cwd()
      vim.ui.select(trees, {
        prompt = "Switch worktree",
        format_item = function(t)
          return ("%s %-40s %s"):format(t.path == here and "*" or " ", t.branch, vim.fn.fnamemodify(t.path, ":~"))
        end,
      }, function(choice)
        if choice then
          switch(choice.path)
        end
      end)
    end)
  end)
end

---Open a zellij tab running Claude rooted at nvim's cwd. Claude fixes its
---working directory at launch, so a worktree needs its own session.
function M.claude_here()
  if not vim.env.ZELLIJ_SESSION_NAME then
    notify("Not inside zellij", vim.log.levels.ERROR)
    return
  end
  local dir = vim.uv.cwd()
  local name = vim.fn.fnamemodify(dir, ":t")
  vim.system({
    "zellij", "run",
    "--direction", "left",
    "--cwd", dir,
    "--name", "cc:" .. name,
    "--", "zsh", "-ic", "claude --ide --dangerously-skip-permissions",
  }, { text = true }, function(res)
    vim.schedule(function()
      if res.code ~= 0 then
        notify(vim.trim(res.stderr), vim.log.levels.ERROR)
      else
        notify("Claude pane open in " .. name)
      end
    end)
  end)
end

function M.setup()
  vim.api.nvim_create_user_command("Worktree", M.pick, { desc = "Switch git worktree" })
  vim.api.nvim_create_user_command("ClaudeHere", M.claude_here, { desc = "Claude tab at cwd" })
end

return M
