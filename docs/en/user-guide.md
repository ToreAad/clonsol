# clonsol user guide

clonsol is a games console inside your computer. You make games in Lisp, the
language that the book *Common Lisp: A Gentle Introduction to Symbolic
Computation* teaches you. The screen is 128 by 128 pixels with 16 colours, and
you draw sprites and make maps, sounds and music in clonsol itself.

## Starting

Start clonsol from the applications menu (look for **clonsol**), or type
`clonsol` in a terminal window. If you unpacked clonsol from a file, start the
program `clonsol` (`clonsol.exe` on Windows) in the directory you got.

This guide, “Functions in clonsol” (`functions.md`) and “Getting started with
clonsol” (`getting-started-with-clonsol.html`), which builds a whole game from
scratch and opens in a browser, are also in the `docs` directory of that file, or, if clonsol was installed with Nix, in
`~/.nix-profile/share/doc/clonsol/`.

The first time clonsol starts, it puts the example games among your own
games. The console welcomes you and says how to open one of them.

### The language

clonsol speaks English or Norwegian. There is one package for each, and that
is what decides the language. To have the other one, type `(use-language :no)`
in the console for Norwegian, or `(use-language :en)` for English, and start
clonsol again. clonsol remembers your choice. `clonsol --language no` chooses
it for one time only. The guides and the example games are still in the language
of the package you have.

In Norwegian the note B is called h, and b means B flat. The score editor (F7)
uses the names of the language it is in. In code a note is always written the
English way.

## The console (F1)

The console is where you talk to Lisp, just as in the book. Type an expression
and press Enter:

```lisp
(+ 2 3)
```

- **Up** and **Down** bring back what you typed before.
- If you have not closed all the parentheses, Enter gives a new line instead of
  evaluating. The console shows which parentheses belong together.
- Below what you type it says which arguments the function you are writing
  wants.
- **Tab** completes the name you are typing. If several names fit, they are
  shown below what you type.
- `(help)` tells briefly how everything works, and `(help 'spr)` tells what
  `spr` does.

## Your games

Press **Ctrl-O**, or click the name of the game at the top of the window, for a
list of your games and the example games. Choose one with the arrows and
**Enter**, or click it. Whatever you have not saved in the game you leave is
kept for you. At the top of the list is “+ New game”: choose it, type the name
and press **Enter**. **Esc** closes the list.

You can also type commands in the console:

| What you want       | Type                             |
|---------------------|----------------------------------|
| see all the games   | `(list-carts)`                   |
| make a new game     | `(new-cart "my-game")`           |
| open a game         | `(load-cart "pong")`             |
| run the game        | **Ctrl-R**, or `(run-cart)`      |
| stop the game       | **Esc**                          |
| save                | **Ctrl-S**, or `(save-cart)`     |

The name of a game is written with small letters, digits and hyphens, and
begins with a letter.

Esc stops the game and takes you back to the console and the editors. Press Esc
again, and the game goes on from where it was. If something is open in an editor
(the help with the keys, a search, a name you are typing or something you have
selected), Esc closes that first.

## The editors

In every tab, **F12** or the **?** button at the top shows which keys work there
(in the editors for sprites, maps, sounds, music and scores the **?** key does
the same). The bottom of the window says what you have selected, and short
messages such as “Saved pong.” come there too; they go away by themselves after a
few seconds.

The keys at the top of the keyboard switch between them:

| Key  | Editor  | What you do there                                          |
|------|---------|------------------------------------------------------------|
| F1   | Console | type Lisp and see what it gives                            |
| F2   | Code    | write the game's program                                   |
| F3   | Sprites | draw the sprites, 8 by 8 pixels                            |
| F4   | Map     | lay the sprites out as a map                               |
| F5   | Sounds  | make sound effects, with the mouse or with the keys as a piano |
| F6   | Music   | put sounds together into songs                             |
| F7   | Score   | write music with notes, as in a score                      |

In all the editors **Ctrl-Z** undoes, and **Ctrl-Y** does it again.

In a wide window the code editor has **the game and the console beside the
code**:

- **▶** over the game (or **F9**) runs the game there, and once more pauses it.
  The buttons next to it run **one frame** at a time (**F10**), start the game
  **again**, and show it in **the whole window**.
- The keys go to one of the three: the code, the console or the game. **Click**
  the one you want to use, or press **F8** to go to the next. When the game has
  the keys there is a frame around it, and **Esc** pauses it.
- The game goes on while you type. Change a function and press **Ctrl-Enter**,
  and you see the difference at once. In the console below you can ask what a
  variable is, or change it, while the game runs.
- **Ctrl-R** and **▶ Run** show the game in the whole window, as in the other
  tabs. If it is already running beside the code, it starts again there.

If the window is too narrow, only the code is shown.

In the code editor:

- The names of the game's code files are at the top. **Click** a name to see
  that file, or use **Ctrl-PgUp** and **Ctrl-PgDn**. If there is no room for all
  the names, **‹** and **›** at each end show the files before and after.
- **+ New file** after the names (or **Ctrl-N**) makes a new code file: type the
  name, for example `enemies`, and press Enter. It becomes `enemies.lisp`. As the
  game grows, it is easier to find your way with the enemies in one file and
  the drawing in another.
- The file you are looking at has a **▾** by its name. Click it to give the file
  a **new name**, **move** it left or right, or **delete** it. The files are
  loaded in the order they stand in, from the left, so a file that makes
  something the others need at once (a `defstruct` or a `defmacro`) must stand to
  the left of them. If you deleted the wrong file, **Ctrl-Z** brings it back.
- **Ctrl and Left or Right** move by a whole word (a name such as `new-ball` is
  one word). With **Shift** as well, you select the words. **Ctrl-Backspace** and
  **Ctrl-Delete** delete a word.
- A **double click** on a name selects it, a **triple click** selects the whole
  line.
- The bar on the far right shows where in the file you are, and how long it is.
  Drag it to scroll.
- **Ctrl-F** searches: every match on the screen gets a frame, **Enter** goes to
  the next and **Shift-Enter** to the one before.
- **Ctrl-Enter** runs the form the cursor is in, so the game uses the new code at
  once. The answer is shown after the form, with a ⇒ in front. If you have
  **selected** something first, Ctrl-Enter runs only that: this way you can try a
  call inside a function, or see what a variable is, without going to the
  console. What the code **prints** (with `print` or `format`) is shown in the
  console beside the code. If there is no room for it, it is shown below the
  code, and **Esc** takes it away.
- The parentheses are **bold** and coloured by how deep they are: the outermost
  are yellow, the next orange, then blue, green, pink and purple. Two parentheses
  of the same colour at the same depth belong together.
- **Ctrl-H** shows the documentation of the name at the cursor.
- **Ctrl-Space** completes a name you have begun to type.
- **Ctrl-D** goes to where a function is defined.
- **Ctrl-T** turns on code hints: when you save, lines with code that is hard to
  read get a small mark, and when the cursor is there, a suggestion is shown at
  the bottom.

## Sprites (F3)

On the large area you draw one sprite, or a block of up to 4 by 4 sprites
(“Block”). With “Grid” on there are thin lines between the pixels, so you see how
large they are. Checks in two greys are colour 0: it is transparent when the game
draws the sprite. “Side by side” shows the sprite three by three, so you can see
whether ground and walls fit together.

The sheet with all the 256 sprites is beside it, 16 in each row, the way the game
counts them: sprite 17 is the second in the second row. Click a sprite to draw
it. Scroll the sheet with the mouse wheel, by dragging with a finger or in the
bar on the right. The frame shows which sprites you are drawing. At the bottom is
the number of the pixel and the colour under the mouse, and the number of the
sprite the mouse points at in the sheet; the colours in the palette have their
numbers on them. Those are the numbers you write in the code, as in
`(spr 17 x y)` and `(cls 1)`.

The buttons with pictures are first the tools, and after them the ones that
mirror, turn, copy, cut, paste and empty the selection or the whole sprite. Hold
the mouse over a button to see what it does and which key it has; on the phone you
hold a finger on it. When you paste, what you copied follows the mouse until you
press where it should go (Esc leaves it). The **right mouse button** takes the
colour under the mouse with any tool, and the button on the side of a pen does the
same. If you hold **Shift** while you draw a rectangle or a circle, it is filled;
it is with “Filled” on too.

## Maps (F4)

The map is 128 tiles wide and 64 high, and each tile is a sprite from the sheet on
the right (in a narrow window it is at the bottom). Choose a sprite in the sheet
and place it with the pencil. The eraser takes tiles away, and with the pencil the
**right mouse button** does the same. Hold the mouse over a tool to see what it does
and which key it has.

Above the sheet you see **the whole map**, small, with a frame around the part you
are working on. Click in it to go there, or drag in it to move.

You move around the map by dragging with the **middle mouse button**, with the
right one (when you are not placing or erasing), or with the left while you hold
**Space** down. On the phone you drag with two fingers. The bars along the edge show
where in the map you are, and you can drag them. The mouse wheel moves the map up
and down, with **Shift** sideways, and with **Ctrl** it zooms it.

With “Screens” on there is a clearer line at every 16th tile: that is how much of
the map one screen of the game shows. **Delete** empties the selection, and
**Ctrl-X** cuts it.

If something is drawn over several sprites, such as a tree two sprites high, you can
place it with one press: drag over the sprites in the sheet, and they become a
stamp. The mouse shows the stamp faintly where it will land, and if you drag with
the pencil, it is placed side by side with itself again and again. Drag with the
picker over the map to use a piece of it as a stamp. **Ctrl-C** copies the
selection, and **Ctrl-V** makes it the stamp, so you place it where you press. The
bottom of the window says how large the stamp is.

## Scores (F7)

Here you write music the way you read it: notes on staves, with clef, key, time
signature and bars. If the piece has several instruments, they are below each other
as in a score, with the bars right under each other and the bar lines through all
the staves. Each staff is one instrument and plays on its own channel, so a piece
can have up to four.

The easiest way is to write with the mouse:

1. Choose how long the note should be: press the picture of a whole note, half
   note, quarter, eighth or sixteenth above the staves. The picture with a dot makes
   the note dotted.
2. Click the staves where the note should be. A pale note shows what you will write
   before you click, and you hear the note at once.
3. Too high or too low? Take hold of the note and drag it up or down.
4. Press **▶ Play** to hear the piece.

At the bottom is a **piano**. If you press a key on it, that note is written where
the blue box is, and the box moves on. The key of the note you just wrote is blue,
so you see where on the piano the notes on the staves are. If the window is low, the
piano makes way for the notes.

The buttons **Write**, **Erase** and **Select** decide what the mouse does on the
staves:

| Button | What the mouse does                                                       |
|--------|---------------------------------------------------------------------------|
| Write  | a click writes a note, or takes hold of the note that is there, so you can drag it |
| Erase  | a click takes the note away (it turns red when you point at it); drag to take more |
| Select | a click puts the blue box there; drag along the staves to select notes    |

After the pictures of notes come **Rest**, **♯** and **♭** (the note a semitone up or
down) and **Delete**, which takes away the note that is blue. The digit or sign in the
corner of a button is the key that does the same.

In the top row you play the piece, choose **piece** and make a new one, add an
instrument, and choose the **tempo** (quarter notes a minute) and whether the piece
should **repeat**.

Each staff is one instrument, and a piece can have up to four. **+ Instrument** adds a
staff at the bottom and asks at once which instrument it should have: flute, clarinet,
oboe, trumpet, violin, bass or drum. The name to the left of each staff has a **▾**:
click it to **change the instrument** or the **clef** (G clef or F clef) of that staff,
or to **remove the staff**. Ctrl-Z undoes this too.

**More** shows the rest, which you seldom need: **Name** and **Delete piece**,
**key**, **time** (4/4, 3/4, 2/4, 6/8, 2/2 or 3/8), **volume** (from ppp to ff) for
the staff the blue box is on, tie, the note a step or an octave up and down, put in
and take away a bar, and copy, cut and paste. clonsol remembers whether you want them
shown.

Everything can also be done with the keys, and that is fastest once you are used to
it:

| Key                     | What it does                                              |
|-------------------------|-----------------------------------------------------------|
| c d e f g a b           | writes that note, with the key's ♯ and ♭                  |
| 1 2 4 8 6               | whole note, half, quarter, eighth, sixteenth              |
| .                       | dotted (half as long again)                               |
| 0                       | rest                                                      |
| t                       | tie to the next note                                      |
| + and -                 | the note a semitone up or down                            |
| Up and Down             | the note one step up or down (with Ctrl: an octave)       |
| Left and Right          | to the previous or next note (with Ctrl: bar)             |
| PgUp and PgDn           | to the staff above or below                               |
| Delete                  | makes the note at the cursor a rest                       |
| Insert and Ctrl-Delete  | puts in or takes away a bar in all the staves             |
| Shift and Left/Right    | selects notes (with Ctrl: whole bars)                     |
| Shift and PgUp/PgDn     | takes in the staff above or below                         |
| Ctrl-C, Ctrl-X, Ctrl-V  | copies, cuts and pastes the selection (or the bar)        |
| Space                   | plays the piece from the bar the cursor is in             |

The note goes in the octave nearest the note before, so a tune goes where you expect.
Just after you have written a note, that is the one +, -, Up, Down and Delete are for,
so you can fix it at once: write f and press +, and it becomes F sharp. Delete takes it
away again, and the next letter is written where it was. If you move the cursor with
Left and Right, the keys are for the note the cursor is on, and then 1 2 4 8 6 and .
make that note longer or shorter.

You hear each note as you write it. Space plays from the beginning of the bar the
cursor is in. If you take hold of a note with the mouse, the keys and the pictures of
notes are for that one: press another picture, and the note gets that length.

If you have selected some notes with Shift, Up and Down, + and -, and Ctrl with Up and
Down move all the selected notes at once, and Delete deletes them. What you copy, you
paste where the cursor is, also in another staff or across a bar line.

**?** shows all the keys, and press **?** again to make them go away. All the pieces in
a game must fit in the 64 sounds and 64 patterns, and when it begins to get crowded, the
status line says how many are free. The **Name** button (under **More**) gives the piece a
new name: type it and press Enter. Remember to change the name in the code too, where the
game says `(music 'piece-1)`.

When you have filled the last bar, the cursor goes on to a new bar after the final bar
line, so you can keep writing. That bar is not part of the piece until you write
something in it: if you leave it, it goes away when you move the cursor, and the piece
ends on its last note. If you want a silent bar at the end, write a rest there.

If you write a note that is longer than what is left of the bar, it goes on in the next
bar with a tie. With **t** just after a note you write the same note once more, tied to
it; if the cursor is on a note, **t** ties it to the next note or takes the tie away.
Tied notes with the same pitch are heard as one long note, and if you change the pitch or
delete it, the tied notes follow. Eighths and sixteenths get beams, beat by beat. There
are no chords or triplets yet.

In the game you play the piece with the name in the status line, for example
`(music 'piece-1)`. clonsol turns the notes into sounds and patterns, which you can see
in the sound editor (F5) and the music editor (F6). It is a good idea to look, but if you
change them there, the changes are written over the next time you change the notes.

The example games `arcade` and `sheet-music` show when the sound editor and when the
score editor suits best, and “Music in clonsol” (`music.md`) explains how they are put
together.

## From the sofa: the editors on the phone

You can draw sprites and maps and write sounds, music and scores from a phone or a tablet,
with a pen or a finger. clonsol must be running on the computer, and the phone must be on
the same network.

1. Type `(web-start)` in the console (or start clonsol with `--web`).
2. Scan the code that comes in the console with the phone, or type in the link.
3. Choose an editor at the top. The console, the code and ▶ Run cannot be used from the
   phone, so they are not there. The name of the game at the top opens the list of
   games.

A short tap is a click. Hold the pen or the finger still for half a second to see what a
button does. Drag with two fingers to scroll. The ⋯ button at the right edge shows four
more buttons: **A−** and **A+** make the text and the buttons smaller and larger (the phone
remembers what you choose), the next chooses where the sound is played (🔊 both places, 📱
only the phone, 💻 only the computer), and ⌨ shows the keyboard. If the screen is narrow or
the text large, the tabs are in one row and the game's name and the buttons in the row
below. The sound comes a small moment after you press, so the piano is good for writing
notes, not for playing fast. All you do is done in the same game as on the computer, and
↓ Save saves it.

The link is secret: whoever has it can change your game. `(web-stop)` stops, and the next
`(web-start)` makes a new link.

With Tailscale on the computer and the phone, the phone need not be on the same network.
Start clonsol with `--web --web-url` and the address `tailscale serve` gives the computer,
and with `--web-owner` and your Tailscale name, and the link works wherever the phone has
Tailscale. The link has no secret part and is the same every time: only you, logged in to
Tailscale, get in.

## Reading the book with clonsol

Everything the book asks you to type, you can type in the console (F1). Chapters 1 and 2
need no computer.

- **One game for each chapter.** Make for example `(new-cart "chapter-6")` and write your
  functions in the code editor (F2). Ctrl-Enter makes them ready to use in the console, and
  Ctrl-S keeps them. What you type only in the console is gone the next time you start
  clonsol. Such a game needs no `draw` or `update`.
- **Files (chapter 9).** The book uses files such as `/usr/dst/timber.dat`, and you have no
  such directory. Write only the file name, `"timber.dat"`, and the file goes in the
  directory `files` inside the directory of the game you have open. There it can never get
  in the way of the game's own files. Files you make yourself are not part of the backups or
  of `(export-cart)`.
- **Names that are taken.** Sometimes the book shows how a function from Common Lisp could
  have been written, such as `nth` in chapter 6. You cannot define that one again, but you
  can give your own another name, such as `my-nth`.
- **Structures (chapter 12).** If you change a `defstruct` while the game runs, for example
  with a new field, the values the game has already made do not fit the new one. The panel
  explains it, and “Start the game all over again” makes new values.
- **Compilation (chapter 14).** clonsol compiles each function as soon as you define it. That
  is why `compile` does not make it faster, although the book shows that it does.
- The book's tools (`step`, `sdraw`, `dtrace`, `dribble`, `ppmx` and the others) work in the
  console. The messages Lisp writes itself, for example from `describe` and `time`, look a
  little different from those in the book.

## When something goes wrong

Then a panel comes up with an explanation and some choices. The game waits while you look at
it:

- Read the explanation. It often says what is wrong and where.
- **g** on a call in the list shows the code where it happened, below the panel, and moves the
  keyboard there.
- **Enter** on a call shows the variables in it, and **Enter** on a variable shows what is in
  it, part by part (Backspace goes back).
- Below the panel is what you were working on: the code or the console. **Tab** moves the
  keyboard there, and **Esc** takes you back to the choices. The keys and the mouse work there
  as usual: the arrow keys, the wheel, clicks and Ctrl-F in the code, and **Ctrl-Enter**
  evaluates the function you have fixed. A click below the panel moves the keyboard there too,
  and a click on the panel moves it back.
- **F1** brings up the console below the panel, and **F2** the code again. The console evaluates
  where the call you have chosen in the call stack is, so you can type the name of a variable in
  the call and see what is in it, or calculate with it: `(* speed 2)`. If you have not chosen a
  call, it is the innermost of your own.
- Choose **Try again** when the code is fixed, and the game goes on. It is always choice number
  1, so **1** or **Enter** chooses it. Under “More choices” are choices that Lisp itself offers.
  Some of them ask you to type a value in the console; **Esc** goes back to the choices.
- The call stack shows the calls of your own functions and the call that went wrong. The calls
  inside clonsol and Lisp are gathered in one line at the bottom; **Enter** on it shows them.
- **r** on a call in the list runs just that call again, with the fixed function, and the program
  goes on from there. `(restart-frame)` in the console does the same.

## Saving and backups

The games are in the directory `~/.local/share/clonsol/carts/`, one game in each directory. The
files there are ordinary Lisp text.

- **Ctrl-S** saves, whichever editor you are in. The bottom of the window says “Saved” and the
  name of the game. Before each save clonsol keeps the version before, so you can go back to it.
- Every minute, what you have changed is saved in a separate backup, so you lose nothing if the
  computer should turn itself off. The same happens when you open another game and when you close
  clonsol, so what you have not saved is never lost.
- The backups are in `~/.local/share/clonsol/backups/`. clonsol keeps the 20 newest, and of the
  older ones the newest from each hour of the last day and from each day of the last month.
- If the console says there is a newer autosave, `(restore-autosave)` brings it back. It is not
  saved until you press Ctrl-S.
- `(list-backups "my-game")` shows the backups, the newest first, and `(restore-cart "my-game")`
  brings back the newest. If you want an older one, write its name too: `(restore-cart "my-game"
  "2026-11-28T14-05-00")`. What you had before becomes a backup itself.
- `(delete-cart "my-game")` deletes a game by moving it to the backups, so
  `(restore-cart "my-game")` can bring it back. `(rename-cart "my-game" "new-name")` gives it a new
  name.

If you want to keep your games somewhere else (a memory stick, another computer), copy the whole
directory `~/.local/share/clonsol/`. The open game can also be packed into one file with
`(export-cart)`, which puts the file `my-game.cart` in your home directory, and it can be unpacked
again with `(import-cart "~/my-game.cart")`. With another name, as `(export-cart "copy.cart")`, the
file goes in your home directory too. The name must end in `.cart`, and the file cannot be put among
the games' own files. `(import-cart "copy.cart")` also looks in your home directory. If the file is
called something that cannot be the name of a game, such as `1st Game.cart`, give the game a
name yourself: `(import-cart "1st Game.cart" "first-game")`.

## The game on a web page

When a game is finished, it can be played in any browser, also on a phone, without clonsol:

- `(export-web :single-file t)` makes one file, `my-game.html`, in your home directory. It can be sent
  to someone and opened straight from the disk with a double click. Beside it is
  `my-game-LICENCES.txt`, which tells what the player program inside the file is made of. The web page
  has the same text, behind the button “Licences”, so it is enough to send the `.html` file.
- `(export-web)` makes the directory `my-game-web` with `index.html`, `raclette.js`, `raclette-web.js`,
  `raclette-web.wasm`, the game as a `.cart` file and `LICENCES.txt`. The directory is smaller and meant
  to be put on a web site (for example itch.io); browsers will not open it from the disk.

The web page gets the game as it is saved, so press Ctrl-S first. The arrow keys, Z and X (and S, F, E,
D, Q and W for player 2) work as in clonsol, and a game controller works too. On a phone there are
buttons on the screen. The sound starts the first time you press something, because browsers play no sound
before that. If there is an error in the game, the explanation is on the screen; there is no restart panel
there, so fix the error in clonsol and make the web page again.

(Exporting a web page needs the player, which comes with clonsol installed with Nix.)

## Updates

When clonsol is updated, your games stay where they are: they are in your own directory, not in the
program. The next time you start clonsol after a new version is installed, it is the new one.

## Getting help

- **Functions in clonsol** (`functions.md`, next to this guide) tells about all the functions for drawing,
  reading the keys and playing sound, with examples.
- `(help)` in the console.
- **Ctrl-H** in the code editor shows what the name at the cursor does.
- `(describe 'name)` and `(documentation 'name 'function)` tell about a function, and
  `(apropos "part-of-name")` finds names.
- The book's tools work in the console: `sdraw`, `dtrace`, `step`, `ppmx`, `inspect` and the others.
- In the inspector (`(inspect value)`, or Enter on a variable in the panel) **s** gives the part you are on
  a new value, and **x** evaluates something with `*inspected*`, which is the value you are looking at.
- Someone else can connect to clonsol from Emacs and help while the game runs. `docs/helping.md` in
  clonsol's source tells how.
