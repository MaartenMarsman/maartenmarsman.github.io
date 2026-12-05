-- Checks publications.bib before every build, and stops the build with a plain message
-- when an entry has an unclosed brace, a key that is used twice, or no title, author or year.
-- Run by Quarto as the project's pre-render script; by hand: quarto run scripts/check-bib.lua

local FILE = "publications.bib"

local f = io.open(FILE, "r")
if not f then
  io.stderr:write(FILE .. ": file not found\n")
  os.exit(1)
end
local lines = {}
for line in f:lines() do table.insert(lines, line) end
f:close()

local problems = {}
local function problem(msg) table.insert(problems, FILE .. ": " .. msg) end

-- Split the file into entries. An entry starts at a line beginning with "@" and ends
-- where its braces are balanced again.
local entries, current, depth = {}, nil, 0
for n, line in ipairs(lines) do
  local key = line:match("^%s*@%w+%s*{%s*([^,%s]*)")
  if key and line:match("^%s*@%w+") then
    if current then
      problem(("entry '%s' (line %d) has a brace that is not closed before the next entry at line %d"):format(current.key, current.line, n))
    end
    current, depth = { key = key, line = n, text = {} }, 0
    table.insert(entries, current)
  end
  if current and not line:match("^%s*%%") then
    table.insert(current.text, line)
    local _, opened = line:gsub("\\[{}]", ""):gsub("{", "")
    local _, closed = line:gsub("\\[{}]", ""):gsub("}", "")
    depth = depth + opened - closed
    if depth < 0 then
      problem(("entry '%s' (line %d) has a closing brace too many at line %d"):format(current.key, current.line, n))
      current = nil
    elseif depth == 0 then
      current = nil
    end
  end
end
if current then
  problem(("entry '%s' (line %d) has a brace that is not closed"):format(current.key, current.line))
end

-- Keys and required fields.
local seen = {}
for _, e in ipairs(entries) do
  if e.key == "" then
    problem(("the entry at line %d has no key"):format(e.line))
  elseif seen[e.key] then
    problem(("the key '%s' is used twice (lines %d and %d)"):format(e.key, seen[e.key], e.line))
  else
    seen[e.key] = e.line
  end
  local fields = {}
  for _, line in ipairs(e.text) do
    local name = line:match("^%s*([%w_-]+)%s*=")
    if name then fields[name:lower()] = true end
  end
  for _, required in ipairs({ "title", "author" }) do
    if not fields[required] and not (required == "author" and fields.editor) then
      problem(("entry '%s' (line %d) has no %s"):format(e.key, e.line, required))
    end
  end
  if not fields.year and not fields.date and not fields.pubstate then
    problem(("entry '%s' (line %d) has no year (give a year, or a pubstate if it is not out yet)"):format(e.key, e.line))
  end
end

-- Anything else the reader itself rejects.
if #problems == 0 then
  local ok, err = pcall(pandoc.read, table.concat(lines, "\n"), "biblatex")
  if not ok then
    problem("could not be read: " .. tostring(err):gsub("%s+", " "))
  end
end

if #problems > 0 then
  io.stderr:write("\nThe publication file has " .. #problems .. (#problems == 1 and " problem" or " problems") .. "; the site was not built.\n")
  for _, p in ipairs(problems) do io.stderr:write("  " .. p .. "\n") end
  io.stderr:write("\n")
  os.exit(1)
end
print(FILE .. ": " .. #entries .. " entries, no problems found")
