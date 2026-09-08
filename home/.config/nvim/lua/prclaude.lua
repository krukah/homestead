local M = {}

local QUERY = [[
query($owner:String!,$repo:String!,$pr:Int!){
  repository(owner:$owner,name:$repo){
    pullRequest(number:$pr){
      reviewThreads(first:100){
        nodes{
          isResolved isOutdated path line startLine originalLine originalStartLine
          comments(first:50){nodes{author{login} body url diffHunk}}
        }
      }
    }
  }
}
]]

local function notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = "PR → Claude" })
end

local function root()
  return vim.fs.root(0, ".git") or vim.uv.cwd()
end

local function run(cmd, cb)
  vim.system(cmd, { cwd = root(), text = true }, function(res)
    vim.schedule(function()
      if res.code ~= 0 then
        notify(vim.trim(res.stderr ~= "" and res.stderr or "gh failed"), vim.log.levels.ERROR)
        return
      end
      cb(vim.trim(res.stdout))
    end)
  end)
end

local function author(comment)
  return comment.author and comment.author.login or "ghost"
end

---@param thread table
---@return integer|nil start_line, integer|nil end_line
local function lines_of(thread)
  local last = thread.line or thread.originalLine
  if not last then
    return nil, nil
  end
  return thread.startLine or thread.originalStartLine or last, last
end

local function label(thread)
  local first = thread.comments.nodes[1]
  local _, last = lines_of(thread)
  local extra = #thread.comments.nodes - 1
  return table.concat({
    thread.isResolved and "✓" or "○",
    thread.isOutdated and "⚠" or " ",
    ("%s:%s"):format(thread.path, last or "?"),
    "@" .. author(first),
    vim.trim(first.body:gsub("%s+", " ")):sub(1, 70),
    extra > 0 and ("(+%d)"):format(extra) or "",
  }, " ")
end

---Write the thread to a markdown file so Claude receives the prose verbatim.
local function scratch_file(pr, thread)
  local dir = vim.fs.joinpath(vim.fn.stdpath("state"), "pr-comments")
  vim.fn.mkdir(dir, "p")
  local first, last = lines_of(thread)
  local out = {
    ("# PR #%d review thread"):format(pr),
    "",
    "## Instructions",
    "",
    "Do these steps in order. Do not edit any file yet.",
    "",
    "1. Explain the review comment in plain language. Say what the reviewer wants and why.",
    "2. Read the code the comment points at. Decide if the comment is valid.",
    "3. If the comment is valid, describe the fix you propose. Then ask me if you must apply it. Wait for my answer.",
    "4. If the comment is not valid, say it is not valid and give the reason. Propose nothing.",
    "",
    ("- File: `%s` lines %s-%s"):format(thread.path, first or "?", last or "?"),
    ("- Resolved: %s / Outdated: %s"):format(tostring(thread.isResolved), tostring(thread.isOutdated)),
    ("- Link: %s"):format(thread.comments.nodes[1].url),
    "",
  }
  for _, c in ipairs(thread.comments.nodes) do
    out[#out + 1] = ("## @%s"):format(author(c))
    out[#out + 1] = ""
    vim.list_extend(out, vim.split(c.body, "\n", { plain = true }))
    out[#out + 1] = ""
  end
  out[#out + 1] = "## Diff hunk at review time"
  out[#out + 1] = ""
  out[#out + 1] = "```diff"
  vim.list_extend(out, vim.split(thread.comments.nodes[1].diffHunk or "", "\n", { plain = true }))
  out[#out + 1] = "```"

  local path = vim.fs.joinpath(dir, ("pr-%d-%s.md"):format(pr, vim.fn.sha256(thread.comments.nodes[1].url):sub(1, 8)))
  vim.fn.writefile(out, path)
  return path
end

local function send(pr, thread)
  local claude = require("claudecode")
  claude.send_at_mention(scratch_file(pr, thread), nil, nil, "PR thread")

  local abs = vim.fs.joinpath(root(), thread.path)
  if vim.uv.fs_stat(abs) == nil then
    notify(("%s is not in the worktree; sent the comment only"):format(thread.path), vim.log.levels.WARN)
    return
  end

  vim.cmd.edit(vim.fn.fnameescape(abs))
  local first, last = lines_of(thread)
  if first then
    local total = vim.api.nvim_buf_line_count(0)
    vim.api.nvim_win_set_cursor(0, { math.min(first, total), 0 })
    vim.cmd.normal({ args = { "zz" }, bang = true })
    claude.send_at_mention(abs, first - 1, math.min(last, total) - 1, "PR thread code")
  else
    claude.send_at_mention(abs, nil, nil, "PR thread code")
  end
end

---@param opts? { pr?: integer, all?: boolean }
function M.pick(opts)
  opts = opts or {}
  run({ "gh", "repo", "view", "--json", "nameWithOwner", "-q", ".nameWithOwner" }, function(nwo)
    local owner, repo = nwo:match("^(.-)/(.+)$")
    local function fetch(pr)
      run({
        "gh", "api", "graphql",
        "-f", "owner=" .. owner,
        "-f", "repo=" .. repo,
        "-F", "pr=" .. pr,
        "-f", "query=" .. QUERY,
      }, function(json)
        local threads = vim.json.decode(json).data.repository.pullRequest.reviewThreads.nodes
        if not opts.all then
          threads = vim.tbl_filter(function(t)
            return not t.isResolved
          end, threads)
        end
        if #threads == 0 then
          notify(("PR #%d has no %sreview threads"):format(pr, opts.all and "" or "unresolved "))
          return
        end
        vim.ui.select(threads, {
          prompt = ("PR #%d review threads"):format(pr),
          format_item = label,
        }, function(choice)
          if choice then
            send(pr, choice)
          end
        end)
      end)
    end

    if opts.pr then
      fetch(opts.pr)
    else
      run({ "gh", "pr", "view", "--json", "number", "-q", ".number" }, function(n)
        fetch(tonumber(n))
      end)
    end
  end)
end

function M.setup()
  vim.api.nvim_create_user_command("PrComments", function(cmd)
    M.pick({ pr = tonumber(cmd.args ~= "" and cmd.args or nil), all = cmd.bang })
  end, { nargs = "?", bang = true, desc = "PR review threads → Claude" })
end

return M
