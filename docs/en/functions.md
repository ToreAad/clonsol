# Functions in clonsol

These are all the functions clonsol has for making games: drawing, writing, reading
the keys, playing sound and music, and managing your games. The rest (arithmetic,
lists, `if`, `defun` and so on) is ordinary Lisp, and the book teaches you that.

Each name is shown with its arguments, the way you write them. Words in *italics* are
arguments you replace with a number or something else. If it says `&optional` before an
argument, you can leave it out; if it says `&key`, you write the name with a colon in
front, as `:flip-x t`.

When the cursor is on a name in the code editor (F2), **Ctrl-H** shows what it does.

## Your game: init, update and draw

A game is three functions you write yourself. clonsol calls them for you:

| Function   | When clonsol calls it                                     |
|------------|-----------------------------------------------------------|
| `(init)`   | once, when the game starts                                |
| `(update)` | 30 times a second: move things, read the keys, calculate  |
| `(draw)`   | right after `update`: draw the screen                     |

```lisp
(defvar *x* 60)

(defun update ()
  (when (btn :right) (incf *x*)))

(defun draw ()
  (cls 1)
  (circfill *x* 64 4 10))
```

You do not need all three. If you define one of them again while the game runs, the game
uses the new one at once.

## The screen and the colours

The screen is 128 by 128 pixels. *x* goes from 0 on the left to 127 on the right, and *y*
from 0 at the top to 127 at the bottom. What you draw outside the screen just disappears.

The colours have numbers from 0 to 15:

| No | Colour    | No | Colour    |
|----|-----------|----|-----------|
| 0  | black     | 8  | red       |
| 1  | night     | 9  | orange    |
| 2  | plum      | 10 | yellow    |
| 3  | forest    | 11 | green     |
| 4  | bark      | 12 | sky       |
| 5  | slate     | 13 | lavender  |
| 6  | silver    | 14 | pink      |
| 7  | white     | 15 | peach     |

If you leave the colour out, clonsol uses the draw colour, which is 7 (white) until you
change it with `color`.

## Drawing

**`(cls &optional colour)`**
Clears the whole screen with *colour* (0, black, if you leave it out). Nearly every `draw`
begins with `cls`.

**`(pset x y &optional colour)`**
Draws one pixel.

**`(pget x y)`**
The colour the pixel *x*, *y* has now. Outside the screen the answer is 0.

**`(line x0 y0 x1 y1 &optional colour)`**
A line from *x0*, *y0* to *x1*, *y1*.

**`(rect x0 y0 x1 y1 &optional colour)`**
The edge of a rectangle with corners at *x0*, *y0* and *x1*, *y1*.

**`(rectfill x0 y0 x1 y1 &optional colour)`**
A filled rectangle. `(rectfill 0 120 127 127 3)` is a strip of grass at the bottom.

**`(circ x y r &optional colour)`**
The edge of a circle with its centre at *x*, *y* and radius *r*.

**`(circfill x y r &optional colour)`**
A filled circle. `(circfill 64 64 10 10)` is a yellow sun in the middle of the screen.

**`(color colour)`**
Changes the draw colour, the one used when you give no colour.

**`(camera &optional x y)`**
Moves everything you draw afterwards *x* pixels left and *y* pixels up, as if a camera
follows along. Use it when the level is larger than the screen. `(camera)` puts the camera
back, for example before you write the score.

**`(clip &optional x y width height)`**
Draw only inside the rectangle that begins at *x*, *y*. `(clip)` lets you draw everywhere
again.

**`(pal &optional from to)`**
Draw the colour *from* as the colour *to*. This way the same sprite can have several colours.
`(pal)` puts all the colours back.

**`(palt &optional colour transparent)`**
Decides which colour is transparent in the sprites. At first it is colour 0. `(palt 0 nil)`
makes black visible, `(palt 12 t)` makes colour 12 transparent. `(palt)` puts everything
back.

## Writing text

**`(text thing x y &optional colour width)`**
Writes *thing* with its top left corner at *x*, *y*. *thing* can be a string in quotation
marks, a number or a symbol. With *width*, long lines are broken between the words. The
answer is the *x* just after the text.

```lisp
(text "Score:" 2 2 7)
(text *score* 30 2 10)
(text (format nil "Lives: ~D" *lives*) 2 10)
```

**`(text-width thing)`**
How many pixels wide the text is. Good for putting something in the middle of the screen:
`(text "The end!" (- 64 (floor (text-width "The end!") 2)) 60)`.

## Sprites and map

You draw the sprites in the sprite editor (**F3**). There are 256 sprites, numbers 0 to 255,
and each is 8 by 8 pixels. You make the map in the map editor (**F4**): a grid of 128 by 64
tiles, where each tile is the number of a sprite. Tile 0 is empty.

**`(spr n x y &key w h flip-x flip-y)`**
Draws sprite *n* with its top left corner at *x*, *y*. With `:w 2 :h 2` four sprites are drawn
as one large one (*n*, the sprite to its right and the two below). `:flip-x t` mirrors it, so
it looks left; `:flip-y t` turns it upside down.

```lisp
(spr 1 *x* *y* :flip-x *facing-left*)
```

**`(sspr sx sy sb sh dx dy &key dw dh flip-x flip-y)`**
Draws a piece of the sprite sheet: the rectangle that begins at pixel *sx*, *sy* and is *sb*
wide and *sh* high, with its top left corner at *dx*, *dy* on the screen. With `:dw` and `:dh`
it is stretched to another size.

**`(sget x y)`** and **`(sset x y colour)`**
Read and change one pixel in the sprite sheet (128 by 128 pixels).

**`(fget n &optional flag)`**
Each sprite has 8 flags, numbers 0 to 7, which you set in the sprite editor. You decide
yourself what they mean, for example “solid ground” or “coin”. `(fget 16 0)` is true if sprite
16 has flag 0.

**`(fset n flag &optional value)`**
Sets the flag: `(fset 16 0 t)` turns flag 0 on, `(fset 16 0 nil)` turns it off.

**`(mget x y)`**
The sprite in tile *x*, *y* of the map. Tiles count in tiles, not pixels: to get from a pixel
on the screen to a tile, divide by 8, `(mget (floor x 8) (floor y 8))`.

**`(mset x y n)`**
Puts sprite *n* in tile *x*, *y*. `(mset 5 3 0)` empties the tile, for example when a coin is
taken.

**`(tilemap &key cx cy x y w h layer)`**
Draws a piece of the map: *w* by *h* tiles (16 by 16 if you leave them out, exactly one
screen) beginning at tile *cx*, *cy*, with its top left corner at pixel *x*, *y* on the
screen. With `:layer` only the tiles that have those flags are drawn.

```lisp
(camera (- *x* 60) 0)
(tilemap :w 32 :h 16)
```

## Keys and mouse

The buttons are called `:left`, `:right`, `:up`, `:down`, `:a` and `:b`.

| Button           | Player 0       | Player 1  |
|------------------|----------------|-----------|
| `:left` `:right` | the arrow keys | S and F   |
| `:up` `:down`    | the arrow keys | E and D   |
| `:a`             | Z              | Q         |
| `:b`             | X              | W         |

A game controller works too: the first two are players 0 and 1.

**`(btn button &optional player)`**
True as long as the button is held down. Use it to walk and run.

**`(btnp button &optional player)`**
True in the frame the button is pressed. If you hold it down, it becomes true again after half a
second and then every now and then. Use it to jump, shoot and choose in menus.

```lisp
(when (btn :left) (decf *x*))
(when (btnp :a) (jump))
(when (btn :right 1) (incf *x2*))   ; player 1
```

**`(mouse-x)`** and **`(mouse-y)`**
Where the mouse is on the screen, in pixels.

**`(mouse-button &optional button)`**
True while the mouse button is held down: 1 is left (the one you get if you leave it out), 2 is
the middle and 3 is right.

**`(mouse-buttonp &optional button)`**
True in the frame the mouse button is pressed, also when you only tap the touchpad quickly. Use
it to click.

```lisp
(when (mouse-buttonp) (pset (mouse-x) (mouse-y) 8))
```

## Sound and music

You make sounds in the sound editor (**F5**) and songs in the music editor (**F6**). Music written
with notes (**F7**) is played with its name, for example `(music 'piece-1)`. You can also write
sounds and songs as Lisp, see below.

**`(sfx sound &key channel loop)`**
Plays the sound *sound*: a number from 0 to 63, or the name from `defsfx`. `:loop t` plays it over
and over. `:channel` chooses one of the four channels (0 to 3); otherwise clonsol finds a free one.
If the music is playing on all four, the sound borrows one of the music's channels while it lasts:
preferably one that is silent just then, otherwise the last. The music takes the channel back when
the sound is finished.

```lisp
(sfx 0)
(sfx 'jump)
```

**`(sfx-stop &optional channel)`**
Stops the sound on *channel*, or all the sounds.

**`(music song &key fade channels)`**
Plays a song: the name from `defsong`, or the number of the pattern it begins with in the music
editor. `:fade 1000` brings it in gradually over one second (1000 milliseconds). With `(music 'tune :channels '(0 1 2))` the music uses only those channels, so the last one is always free for sound effects.
Without `:channels` the music has all four.

**`(music-stop &key fade)`**
Stops the music, or lets it fade out over `:fade` milliseconds.

### Sounds and songs as Lisp

A tune is a list of notes. A note is a letter and a number: `c4`, `d4`, `e4`, `f4`, `g4`, `a4`,
`b4`, then `c5` an octave higher. `cs4` or `c#4` is a semitone up (C sharp), and `eb4` a semitone
down (E flat). `-` is a rest.

**`(defsfx name (option ...) note ...)`**
Makes the sound *name* from the notes written out. The options are:

| Option     | What it is                                         | At first |
|------------|----------------------------------------------------|-------|
| `:speed`   | how long each note lasts, 1 is fastest             | 8     |
| `:wave`    | `:triangle`, `:sawtooth`, `:square`, `:pulse`, `:narrow-pulse`, `:sine` or `:noise` | `:square` |
| `:volume`  | from 0 (silent) to 7 (loudest)                     | 5     |
| `:effect`  | `:none`, `:slide`, `:vibrato`, `:drop`, `:fade-in`, `:fade-out`, `:fast-arpeggio` or `:slow-arpeggio` | `:none` |
| `:loop`    | `t` to play the sound over and over                | `nil` |

```lisp
(defsfx jump (:speed 2 :wave :square :effect :slide) c4 g4)
(defsfx coin (:speed 4 :wave :pulse) e5 a5)
```

A note can have options of its own: `(c4 :wave :sine :volume 7)`.

**`(defsong name (option ...) pattern ...)`**
Makes the song *name*. Each pattern is a list with one sound for each channel that should play at
the same time, and the patterns are played one after the other. The song begins again when it is
finished, unless the option is `:loop nil`.

```lisp
(defsong tune () (melody bass) (melody2 bass))
```

**`(sound name notes &key speed wave volume effect loop)`**
Like `defsfx`, but *notes* is a list that is evaluated, so you can make tunes with `append`,
`reverse`, `mapcar` and your own functions. Remember the quote mark in front of the name:
`(sound 'stairs (append up down) :speed 6)`.

**`(song name patterns &key loop)`**
Like `defsong`, but *patterns* is a list that is evaluated:
`(song 'canon '((jacques jacques-high bass)))`.

**`(transpose notes semitones)`**
The same tune moved up (or down, with a negative number) so many semitones. 12 is an octave:
`(transpose '(c4 e4 g4) 12)` is `(c5 e5 g5)`.

**`(repeat-notes notes times)`**
The tune played so many times in a row.

**`(sfx-code sound)`**
The `defsfx` form that makes a sound you have made in the sound editor, so you can copy it into the
code.

## Time

**`(frame-count)`**
How many frames have been drawn since the game started. There are 30 frames a second, so
`(mod (frame-count) 30)` goes from 0 to 29 every second.

**`(seconds)`**
How many seconds the game has run, as a decimal number.

Arithmetic, `random`, `floor`, `mod` and the rest come from Common Lisp and are in the book.
`(random 128)` is a random number from 0 to 127.

## Your games

You type these in the console (**F1**).

| Function                         | What it does                                              |
|----------------------------------|-----------------------------------------------------------|
| `(list-carts)`                   | shows all your games                                      |
| `(new-cart "name")`              | makes a new game and opens it                             |
| `(load-cart "name")`             | opens a game                                              |
| `(save-cart)`                    | saves (the same as Ctrl-S)                                |
| `(run-cart)`                     | runs the game from the beginning (the same as Ctrl-R)     |
| `(stop-cart)`                    | stops the game (the same as Esc)                          |
| `(reload-cart)`                  | reads the code again, but the variables keep their values |
| `(reset-cart)`                   | forgets everything the game remembers, and starts it all over again |
| `(export-cart)`                  | packs the game into one file in your home directory       |
| `(import-cart "~/name.cart")`    | unpacks a game from such a file                           |
| `(export-web :single-file t)`    | makes one .html file that plays the game in a browser     |
| `(export-web)`                   | makes a directory with the game as a web page, for a web site |
| `(rename-cart "name" "new")`     | gives a game a new name                                   |
| `(delete-cart "name")`           | deletes a game (it goes among the backups)                |
| `(restore-autosave)`             | brings back the autosave of the open game                 |
| `(list-backups "name")`          | shows the backups of a game, the newest first             |
| `(restore-cart "name")`          | brings back a game from the newest backup                 |
| `(help)`                         | a short overview of keys and commands                     |
| `(help 'spr)`                    | what `spr` (or another function) does                     |
| `(watch '*score*)`               | shows the value below the game while it runs              |
| `(unwatch '*score*)`             | stops showing it (`(unwatch)` takes them all away)        |
| `(use-language :no)`             | clonsol is in Norwegian from the next time you start it (`:en` for English) |

## The book's tools

The tools from the book work in the console: `sdraw` draws a list as boxes and arrows, `dtrace`
shows each call to a function, `step` goes through the code one step at a time, and `ppmx` shows what
a macro turns into. `describe`, `inspect`, `documentation`, `apropos`, `time` and `room` work too.
