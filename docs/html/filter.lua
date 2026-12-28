-- Pandoc filter for the HTML guides: key caps, function cards, colour
-- swatches and links between the guides.

local palette = {
  svart = "#000000", natt = "#1d2240", plomme = "#6b2d5c", skog = "#1f6b3a",
  bark = "#8a4b2a", skifer = "#5a5f6e", ["sølv"] = "#b8bcc8", hvit = "#f4f1e8",
  ["rød"] = "#e23c3c", oransje = "#f28a2e", gul = "#f5d63d", ["grønn"] = "#5fcf4f",
  himmel = "#3fa7e8", lavendel = "#8f7ee0", rosa = "#f08cb8", fersken = "#f5c9a0",
  black = "#000000", night = "#1d2240", plum = "#6b2d5c", forest = "#1f6b3a",
  slate = "#5a5f6e", silver = "#b8bcc8", white = "#f4f1e8",
  red = "#e23c3c", orange = "#f28a2e", yellow = "#f5d63d", green = "#5fcf4f",
  sky = "#3fa7e8", lavender = "#8f7ee0", pink = "#f08cb8", peach = "#f5c9a0",
}

local pages = {
  ["funksjoner.md"] = "funksjoner.html",
  ["brukerveiledning.md"] = "brukerveiledning.html",
  ["functions.md"] = "functions.html",
  ["music.md"] = "music.html",
}

local function is_key (s)
  return s:match("^Ctrl%-%S+$") or s:match("^F%d$")
    or s == "Esc" or s == "Enter" or s == "Tab" or s == "Opp" or s == "ned"
    or s == "Up" or s == "Down"
    or s == "g"
end

function Strong (el)
  local s = pandoc.utils.stringify(el)
  if is_key(s) then
    return pandoc.RawInline("html", "<kbd>" .. s .. "</kbd>")
  end
end

function Code (el)
  local target = pages[el.text]
  if target then
    return pandoc.Link({el}, target)
  end
end

-- A paragraph that starts with a bold code signature, up to the first line
-- break, is a function entry: put the signature on its own line in a card.
function Para (el)
  local first = el.content[1]
  if not (first and first.t == "Strong" and first.content[1]
          and first.content[1].t == "Code") then
    return nil
  end
  local sig, rest, seen_break = pandoc.List(), pandoc.List(), false
  for _, inline in ipairs(el.content) do
    if seen_break then
      rest:insert(inline)
    elseif inline.t == "SoftBreak" or inline.t == "LineBreak" then
      seen_break = true
    else
      sig:insert(inline)
    end
  end
  if not seen_break then return nil end
  -- Break the signature only between words, never inside flip-x.
  sig = pandoc.Inlines(sig):walk {
    Code = function (c)
      local words = {}
      for word in c.text:gmatch("%S+") do
        words[#words + 1] = '<span class="ord">' .. word:gsub("&", "&amp;"):gsub("<", "&lt;") .. '</span>'
      end
      return pandoc.RawInline("html", "<code>" .. table.concat(words, " ") .. "</code>")
    end,
  }
  return pandoc.Div({pandoc.Div({pandoc.Plain(sig)}, {class = "signatur"}),
                     pandoc.Para(rest)},
                    {class = "funksjon"})
end

function Table (tbl)
  local head = pandoc.utils.stringify(tbl.head)
  if not (head:find("Farge") or head:find("Colour")) then return nil end
  return tbl:walk {
    Str = function (s)
      local rgb = palette[s.text]
      if rgb then
        return {
          pandoc.RawInline("html",
            '<span class="farge" style="background:' .. rgb .. '"></span>'),
          s,
        }
      end
    end,
  }
end

-- The first-level heading is the page title; the template shows it.
function Pandoc (doc)
  local blocks = pandoc.List()
  for _, block in ipairs(doc.blocks) do
    if block.t == "Header" and block.level == 1 and not doc.meta.title then
      doc.meta.title = pandoc.MetaInlines(block.content)
    else
      blocks:insert(block)
    end
  end
  doc.blocks = blocks
  return doc
end
