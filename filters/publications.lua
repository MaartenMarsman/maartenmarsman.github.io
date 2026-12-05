-- Renders publications.bib as a publication list. Adapted from the BGM Lab website
-- (filters/publications.lua there), with the same fields in the .bib file, so entries
-- can be copied between the two sites.
--
--   {{< publications >}}                    every entry: in press and submitted first, then by year
--   {{< publications limit=6 >}}            the newest published or in-press entries, ungrouped
--   {{< publications keyword=selected >}}   entries whose `keywords` field contains the keyword
--   {{< publications keyword=selected limit=5 fallback=recent >}}
--                                           the same, and the newest entries while none is marked
--
-- Each entry gets link buttons and a "Cite" box with the reference in APA style and as BibTeX.
-- See the comment at the top of publications.bib for the fields used here.

local LONG = 12 -- author lists longer than this are shortened, with a button for the rest
local HIGHLIGHT = "Marsman, M." -- shown in bold; several names are separated by ";"

-- Extra fields that become link buttons, in this order (after "Paper").
local LINK_FIELDS = {
  { "preprint", "Preprint" }, { "pdf", "PDF" }, { "code", "Code" }, { "data", "Data" },
  { "osf", "OSF" }, { "tutorial", "Tutorial" }, { "blog", "Blog post" }, { "slides", "Slides" },
}
-- Fields that are only for the website and are left out of the BibTeX visitors copy.
local SITE_ONLY = { note = true, keywords = true }
for _, f in ipairs(LINK_FIELDS) do SITE_ONLY[f[1]] = true end

local STATUS = {
  submitted = "Submitted", accepted = "Accepted", forthcoming = "Accepted",
  inpress = "In press", prepublished = "Preprint",
}
local STATUS_ORDER = { ["In press"] = 1, Accepted = 2, Submitted = 3, Preprint = 4 }

local function project_path(p)
  return pandoc.path.join({ quarto.project.directory or ".", p })
end

local function read_file(p)
  local f = assert(io.open(p, "r"), "cannot open " .. p)
  local s = f:read("a")
  f:close()
  return s
end

local function str(x)
  return x and pandoc.utils.stringify(x) or ""
end

local function esc(s)
  return (s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;"))
end

local function first_char(s)
  return s:match("^[%z\1-\127\194-\244][\128-\191]*") or ""
end

-- "Eric-Jan" -> "E.-J.", "Jonas M. B." -> "J. M. B."
-- Names are split and trimmed on plain spaces only. Lua's %s can also match the
-- byte 0xA0, which is the second half of letters such as "Š" and "à" in UTF-8.
local function initials(given)
  local parts = {}
  for word in given:gmatch("[^ \t\r\n]+") do
    local pieces = {}
    for piece in word:gmatch("[^%-]+") do
      table.insert(pieces, first_char(piece) .. ".")
    end
    table.insert(parts, table.concat(pieces, "-"))
  end
  return table.concat(parts, " ")
end

local function surname(person)
  local particle = str(person["non-dropping-particle"] or person["dropping-particle"])
  local family = str(person.family)
  return particle ~= "" and (particle .. " " .. family) or family
end

-- Names shown in bold, keyed as "surname|first initial".
local function highlighted(spec)
  local members = {}
  for name in (spec ~= "" and spec or HIGHLIGHT):gmatch("[^;]+") do
    local last, given = name:match("^[ \t\r\n]*(.-)[ \t\r\n]*,[ \t\r\n]*(.-)[ \t\r\n]*$")
    if last then members[last:lower() .. "|" .. first_char(given):lower()] = true end
  end
  return members
end

-- Raw text and extra fields of each entry, which pandoc's BibTeX reader does not keep.
local function raw_entries(raw)
  local out = {}
  for entry, key in raw:gmatch("(@%w+%s*{%s*([^,%s]+)%s*,.-\n})") do
    local fields, kept = {}, {}
    for line in entry:gmatch("[^\n]+") do
      local name, value = line:match("^%s*(%w+)%s*=%s*[{\"](.-)[}\"]%s*,?%s*$")
      if name then fields[name:lower()] = value end
      if not (name and SITE_ONLY[name:lower()]) then table.insert(kept, line) end
    end
    -- the last kept field must not end with a comma
    kept[#kept - 1] = kept[#kept - 1]:gsub(",%s*$", "")
    out[key] = { fields = fields, bibtex = table.concat(kept, "\n") }
  end
  return out
end

-- BibTeX readers put titles in lower case, except for words in braces. The file is
-- written in the case it should appear in, so each title, book title and journal name
-- is protected as a whole before the file is read.
local KEEP_CASE = { title = true, booktitle = true, journal = true }
local function protect_case(raw)
  local out = {}
  for line in (raw .. "\n"):gmatch("(.-)\n") do
    local indent, name, eq, value, tail = line:match("^(%s*)([%w_-]+)(%s*=%s*){(.*)}(,?%s*)$")
    if name and KEEP_CASE[name:lower()] then
      line = indent .. name .. eq .. "{{" .. value .. "}}" .. tail
    end
    table.insert(out, line)
  end
  return table.concat(out, "\n")
end

-- The reference of every entry in APA style, as HTML, keyed by entry id.
local function apa_references(refs)
  -- BibTeX reads "van den Bergh" as a prefix that is dropped behind the first name
  -- ("Bergh, D. van den"). Keeping it with the surname gives "van den Bergh, D.".
  for _, ref in ipairs(refs) do
    for _, role in ipairs({ "author", "editor" }) do
      for _, person in ipairs(ref[role] or {}) do
        if person["dropping-particle"] then
          person["non-dropping-particle"] = person["dropping-particle"]
          person["dropping-particle"] = nil
        end
      end
    end
  end
  -- "in press" belongs in the reference; "submitted" and "prepublished" do not.
  for _, ref in ipairs(refs) do
    local status = str(ref.status):lower()
    if status ~= "" and not (status:match("press") or status:match("accept") or status:match("forthcoming")) then
      ref.status = nil
    end
  end
  local nocite = pandoc.Inlines({})
  for _, ref in ipairs(refs) do
    nocite:insert(pandoc.Cite({ pandoc.Str("@" .. ref.id) }, { pandoc.Citation(ref.id, "NormalCitation") }))
  end
  local doc = pandoc.Pandoc({}, {
    references = refs,
    nocite = pandoc.MetaInlines(nocite),
    csl = project_path("filters/apa.csl"),
    lang = "en-US",
  })
  local out = {}
  pandoc.utils.citeproc(doc):walk({
    Div = function(div)
      local id = div.identifier:match("^ref%-(.+)$")
      if id then out[id] = pandoc.write(pandoc.Pandoc(div.content), "html") end
    end,
  })
  return out
end

local function has_keyword(ref, kw)
  for k in str(ref.keyword):gmatch("[^,;]+") do
    if k:match("^[ \t\r\n]*(.-)[ \t\r\n]*$"):lower() == kw then return true end
  end
  return false
end

local function as_url(v)
  v = v:match("^[ \t\r\n]*(.-)[ \t\r\n]*$")
  if v:match("^10%.%d%d%d%d+/") then return "https://doi.org/" .. v end
  return v
end

local function prepare(ref, raw, members, apa)
  local extra = raw[ref.id] or { fields = {}, bibtex = "" }
  local f = extra.fields

  local pubstate = (f.pubstate or ""):lower():gsub("[%s%-]", "")
  local doi = str(ref.doi or ref.DOI):gsub("^https?://dx%.doi%.org/", ""):gsub("^https?://doi%.org/", "")
  local url = str(ref.url or ref.URL)
  local paper = doi ~= "" and ("https://doi.org/" .. doi) or (url ~= "" and url or nil)

  local links = {}
  local preprint_only = doi == "" and (url:match("arxiv%.org") or url:match("osf%.io") or url:match("psyarxiv"))
  if paper then table.insert(links, { preprint_only and "Preprint" or "Paper", paper }) end
  for _, lf in ipairs(LINK_FIELDS) do
    if f[lf[1]] and f[lf[1]] ~= "" then table.insert(links, { lf[2], as_url(f[lf[1]]) }) end
  end

  local authors = {}
  for _, person in ipairs(ref.author or {}) do
    local last, given = surname(person), str(person.given)
    table.insert(authors, {
      name = given ~= "" and (last .. ", " .. initials(given)) or last,
      bold = members[last:lower() .. "|" .. first_char(given):lower()] or false,
    })
  end

  local issued = str(ref.issued)
  return {
    id = ref.id,
    title = str(ref.title),
    authors = authors,
    year = issued:match("^(%d%d%d%d)") or "",
    month = tonumber(issued:match("^%d%d%d%d%-(%d%d)")) or 0,
    venue = str(ref["container-title"]) ~= "" and str(ref["container-title"]) or str(ref.publisher),
    volume = str(ref.volume),
    issue = str(ref.issue),
    pages = str(ref.page),
    status = STATUS[pubstate] or (pubstate ~= "" and f.pubstate or nil),
    note = f.note,
    href = links[1] and links[1][2],
    links = links,
    bibtex = extra.bibtex,
    apa = apa[ref.id] or "",
  }
end

-- Accented letters are sorted as their plain letter.
local FOLD = {
  ["à"] = "a", ["á"] = "a", ["â"] = "a", ["ä"] = "a", ["ã"] = "a", ["å"] = "a", ["č"] = "c", ["ç"] = "c",
  ["è"] = "e", ["é"] = "e", ["ê"] = "e", ["ë"] = "e", ["ě"] = "e", ["ì"] = "i", ["í"] = "i", ["î"] = "i", ["ï"] = "i",
  ["ñ"] = "n", ["ň"] = "n", ["ò"] = "o", ["ó"] = "o", ["ô"] = "o", ["ö"] = "o", ["õ"] = "o", ["ø"] = "o",
  ["ř"] = "r", ["š"] = "s", ["ß"] = "ss", ["ù"] = "u", ["ú"] = "u", ["û"] = "u", ["ü"] = "u", ["ý"] = "y", ["ž"] = "z",
}
-- Alphabetical order as in an APA reference list: by the first author's surname as it is
-- printed ("van den Bergh" under v), then the further authors, then the title.
local function sort_key(p)
  local names = {}
  for _, a in ipairs(p.authors) do table.insert(names, a.name) end
  local key = pandoc.text.lower(table.concat(names, " | ") .. " || " .. p.title)
  return (key:gsub("[\194-\244][\128-\191]*", function(ch) return FOLD[ch] or ch end))
end

-- APA-style "A, B, & C", with "…" wherever authors are skipped.
local function author_html(authors, indices)
  local out = {}
  for k, i in ipairs(indices) do
    local sep = ""
    if k > 1 then
      sep = ", "
      if i - indices[k - 1] > 1 then sep = sep .. "…, " end
      if k == #indices then sep = sep .. "&amp; " end
    end
    local a = authors[i]
    table.insert(out, sep .. (a.bold and ("<strong>" .. esc(a.name) .. "</strong>") or esc(a.name)))
  end
  return table.concat(out)
end

local function pub_html(p, show_year)
  local n = #p.authors
  local all = {}
  for i = 1, n do all[i] = i end
  local short = all
  if n > LONG then
    local keep = { [1] = true, [2] = true, [3] = true, [n] = true }
    for i, a in ipairs(p.authors) do if a.bold then keep[i] = true end end
    short = {}
    for i = 1, n do if keep[i] then table.insert(short, i) end end
  end

  local h = {}
  local title = esc(p.title)
  if p.href then title = '<a href="' .. esc(p.href) .. '">' .. title .. "</a>" end
  table.insert(h, '<li class="pub" data-year="' .. esc(p.year) .. '">')
  table.insert(h, '<p class="pub-title">' .. title .. "</p>")

  local authors = '<span class="short">' .. author_html(p.authors, short) .. "</span>"
  if n > LONG then
    authors = authors .. '<span class="full" hidden>' .. author_html(p.authors, all) .. "</span>"
      .. '<button class="more" type="button" aria-expanded="false" data-n="' .. n .. '">all ' .. n .. " authors</button>"
  end
  table.insert(h, '<p class="pub-authors">' .. authors .. "</p>")

  local venue = {}
  if p.venue ~= "" then table.insert(venue, "<em>" .. esc(p.venue) .. "</em>") end
  if p.volume ~= "" then table.insert(venue, ", <em>" .. esc(p.volume) .. "</em>") end
  if p.issue ~= "" then table.insert(venue, "(" .. esc(p.issue) .. ")") end
  if p.pages ~= "" then table.insert(venue, ", " .. esc(p.pages)) end
  if show_year and p.year ~= "" and not p.status then table.insert(venue, " · " .. p.year) end
  if p.status then table.insert(venue, ' <span class="status">' .. esc(p.status) .. "</span>") end
  if #venue > 0 then table.insert(h, '<p class="pub-venue">' .. table.concat(venue) .. "</p>") end

  if p.note then table.insert(h, '<p class="pub-note">' .. esc(p.note) .. "</p>") end

  local chips = {}
  for _, l in ipairs(p.links) do
    local arrow = l[2]:match("^https?:") and ' <span class="arrow">↗</span>' or ""
    table.insert(chips, '<a class="chip" href="' .. esc(l[2]) .. '">' .. esc(l[1]) .. arrow .. "</a>")
  end
  table.insert(chips, '<button class="chip cite" type="button" aria-expanded="false">Cite</button>')
  table.insert(h, '<div class="pub-links">' .. table.concat(chips) .. "</div>")

  table.insert(h, '<div class="cite-box" hidden>')
  table.insert(h, '<div class="cite-tabs" role="tablist" aria-label="Citation format">'
    .. '<button class="cite-tab is-active" type="button" role="tab" aria-selected="true" data-format="apa">APA</button>'
    .. '<button class="cite-tab" type="button" role="tab" aria-selected="false" data-format="bibtex">BibTeX</button>'
    .. '<button class="copy" type="button">Copy</button></div>')
  table.insert(h, '<div class="cite-panel cite-apa" role="tabpanel" data-format="apa">' .. p.apa .. "</div>")
  table.insert(h, '<div class="cite-panel cite-bibtex" role="tabpanel" data-format="bibtex" hidden><pre>' .. esc(p.bibtex) .. "</pre></div>")
  table.insert(h, "</div>")
  table.insert(h, "</li>")
  return table.concat(h, "\n")
end

local function list_block(pubs, show_year)
  local items = {}
  for _, p in ipairs(pubs) do table.insert(items, pub_html(p, show_year)) end
  return pandoc.RawBlock("html", '<ol class="pub-list">\n' .. table.concat(items, "\n") .. "\n</ol>")
end

local SCRIPT = [[
<script>
// Publication lists: the "Cite" box with its format tabs and copy button, and "all N authors".
document.addEventListener("click", async (ev) => {
  const btn = ev.target.closest("button");
  const pub = btn && btn.closest(".pub");
  if (!pub) return;
  const box = pub.querySelector(".cite-box");
  if (btn.classList.contains("cite")) {
    const open = btn.getAttribute("aria-expanded") !== "true";
    btn.setAttribute("aria-expanded", String(open));
    box.hidden = !open;
  } else if (btn.classList.contains("cite-tab")) {
    for (const tab of box.querySelectorAll(".cite-tab")) {
      const active = tab === btn;
      tab.classList.toggle("is-active", active);
      tab.setAttribute("aria-selected", String(active));
    }
    for (const panel of box.querySelectorAll(".cite-panel")) {
      panel.hidden = panel.dataset.format !== btn.dataset.format;
    }
  } else if (btn.classList.contains("copy")) {
    const panel = box.querySelector(".cite-panel:not([hidden])");
    const plain = panel.innerText.trim();
    try {
      if (panel.dataset.format === "apa" && window.ClipboardItem) {
        // Copy as formatted text as well, so italics survive a paste into a word processor.
        await navigator.clipboard.write([new ClipboardItem({
          "text/html": new Blob([panel.innerHTML], { type: "text/html" }),
          "text/plain": new Blob([plain], { type: "text/plain" }),
        })]);
      } else {
        await navigator.clipboard.writeText(plain);
      }
      btn.textContent = "Copied";
    } catch {
      btn.textContent = "Select and copy";
    }
    setTimeout(() => (btn.textContent = "Copy"), 1600);
  } else if (btn.classList.contains("more")) {
    const open = btn.getAttribute("aria-expanded") !== "true";
    btn.setAttribute("aria-expanded", String(open));
    pub.querySelector(".short").hidden = open;
    pub.querySelector(".full").hidden = !open;
    btn.textContent = open ? "fewer authors" : `all ${btn.dataset.n} authors`;
  }
});
</script>
]]
local script_added = false

return {
  ["publications"] = function(args, kwargs)
    if not script_added then
      quarto.doc.include_text("after-body", SCRIPT)
      script_added = true
    end

    local file = str(kwargs["file"])
    if file == "" then file = "publications.bib" end
    local raw = read_file(project_path(file))
    local refs = pandoc.read(protect_case(raw), "biblatex").meta.references or {}
    local extra = raw_entries(raw)
    local members = highlighted(str(kwargs["highlight"]))
    local apa = apa_references(refs)

    local keyword = str(kwargs["keyword"]):lower()
    local limit = tonumber(str(kwargs["limit"]))

    -- With fallback=recent, a keyword that no entry carries yet is ignored.
    if keyword ~= "" and str(kwargs["fallback"]) == "recent" then
      local any = false
      for _, ref in ipairs(refs) do
        if has_keyword(ref, keyword) then any = true break end
      end
      if not any then keyword = "" end
    end

    local pubs = {}
    for i, ref in ipairs(refs) do
      if keyword == "" or has_keyword(ref, keyword) then
        local p = prepare(ref, extra, members, apa)
        p.order = i
        if not (limit and keyword == "" and (p.status == "Submitted" or p.status == "Preprint")) then
          table.insert(pubs, p)
        end
      end
    end

    -- Ungrouped lists, newest first (in press counts as newest)
    if limit or keyword ~= "" then
      local function recency(p)
        if p.status then return math.huge end
        return (tonumber(p.year) or 0) * 100 + p.month
      end
      table.sort(pubs, function(a, b)
        local ra, rb = recency(a), recency(b)
        if ra ~= rb then return ra > rb end
        return a.order < b.order
      end)
      local shown = pubs
      if limit then
        shown = {}
        for i = 1, math.min(limit, #pubs) do shown[i] = pubs[i] end
      end
      return list_block(shown, true)
    end

    -- Full list: in press and submitted (by status), then by year; alphabetical by first author within a group
    local forthcoming, years, by_year = {}, {}, {}
    for _, p in ipairs(pubs) do
      if p.status then
        table.insert(forthcoming, p)
      else
        local y = p.year ~= "" and p.year or "Other"
        if not by_year[y] then
          by_year[y] = {}
          table.insert(years, y)
        end
        table.insert(by_year[y], p)
      end
    end
    for _, p in ipairs(pubs) do p.key = sort_key(p) end
    local function alphabetical(a, b)
      if a.key ~= b.key then return a.key < b.key end
      return a.order < b.order
    end
    table.sort(forthcoming, function(a, b)
      local sa, sb = STATUS_ORDER[a.status] or 9, STATUS_ORDER[b.status] or 9
      if sa ~= sb then return sa < sb end
      return alphabetical(a, b)
    end)
    for _, list in pairs(by_year) do table.sort(list, alphabetical) end
    table.sort(years, function(a, b) return (tonumber(a) or 0) > (tonumber(b) or 0) end)

    local blocks = pandoc.Blocks({})
    if #forthcoming > 0 then
      blocks:insert(pandoc.Header(2, "In press and submitted", { id = "in-press-and-submitted", class = "group-label" }))
      blocks:insert(list_block(forthcoming, false))
    end
    for _, y in ipairs(years) do
      blocks:insert(pandoc.Header(2, y, { id = "year-" .. y, class = "group-label" }))
      blocks:insert(list_block(by_year[y], false))
    end
    return blocks
  end,
}
