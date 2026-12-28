# Music in clonsol

clonsol has two ways of making music. Both end up in the same sounds and patterns, and the game plays
them with `music`. The difference is how you write them:

| | Sounds and patterns (F5 and F6) | Scores (F7) |
|---|---|---|
| You write | one note at a time, with wave, volume and effect | notes with lengths, in bars, with a key and a time signature |
| Several instruments | four channels, each with its sound in each pattern | staves below each other, as in a score |
| Suits best | sound effects, drums, notes that slide or drop, fast chords | tunes, music in parts, anything you could have played from sheet music |
| Example game | `arcade` | `sheet-music` |

Open the example games with `(load-cart "arcade")` or `(load-cart "sheet-music")` in the console, and run
them with Ctrl-R. The top of the code (F2) says how each of them is put together.

## A little about sound in clonsol

- A **sound** (F5) is up to 32 notes. Each note has a pitch, a **wave** (triangle, sawtooth, square, pulse,
  narrow pulse, sine or noise), a **volume** from 0 to 7 and an **effect**. The sound has a **speed**: how
  many ticks each note lasts, and there are 120 ticks a second.
- A **pattern** (F6) has four **channels**, and each channel plays one sound (or nothing). The patterns are
  played one after the other. A pattern with “|: start” and one with “:| end” make a loop; after “stop” the
  music ends.
- There are 64 sounds and 64 patterns in each game.
- A note that is the same as the one before is heard as one long note. Four equal notes in a row are
  therefore one long note, not four short ones.

## Finding your way in the sound editor

- To the left of the bars it says what each field is: **Note** (how high the note is), **Volume**, **Wave** and
  **Effect**. The faint lines across the note field are each C, with the name beside them: C3, C4, C5 and so on.
- The colour of a bar is the wave. The buttons for the waves have the same colour at the bottom, so you see
  which colour is which.
- Hold the mouse over a note, and its number, name (such as “e4”), wave, volume and effect are shown at the
  bottom of the window.
- On the left is a **list of the sounds** the game has, with number, name and a small picture of the notes. Press
  one to open it. **New sound** over the list opens the first free one.
- **All ▾** shows all the 64 sounds, also the empty ones, which are grey. In a narrow window, where there is no
  room for the list, you find the sounds there.
- When you change sound, the cursor is on the first note. **Home** moves it there, and **End** to just after the
  last note, where the sound goes on.
- The sound editor and the music editor open on the first sound and the first pattern the game has, not
  necessarily number 0.
- The music editor (F6) has the same list. Press a sound to hear it, and **drag it to a channel** to put it there.
  Each channel also has its own **All ▾**: press a sound there, and it goes in the channel.
- At the top of the music editor the song is a row of cards, one for each pattern. **Left and Right** go to the
  pattern before and after, **Up and Down** to the channel above and below.
- Sounds made in the code with `defsfx` get the highest free numbers, from 63 downwards. If sound 0 is empty, the
  sounds may be at the other end: look under **All ▾**.

## arcade: sound built note by note

Arcade has sound effects (jump, coin, laser, explosion, power-up) and a small song that goes round and round.
None of it would look good as a score, but all of it is easy to make in the sound editor:

| Sound | Name | How it is made |
|---|---|---|
| 0 | jump | square; c4 e4 g4 c5 e5 with the effect **slide**, so each note slides up from the one before |
| 1 | coin | pulse; b5 and then e6, which dies away with **out** at the end |
| 2 | explosion | **noise** with **drop**, lower and softer for each note |
| 3 | laser | sawtooth with **drop**: the note falls to nothing |
| 4 | power-up | triangle; a broken chord that goes quickly upwards |
| 8 | drums | noise: a low note with drop is a bass drum, a high note with out is a snare drum, a very high and soft note is a hi-hat |
| 9 | drum-roll | the same drums, with a roll at the end |
| 10 | bass | triangle; the root, the octave above, and a **slide** down to the fifth |
| 11 | chords | pulse; four notes at a time with **fast arp** |
| 12 | melody-a | square; the tune the first time, with **vibrato** on the long notes |
| 13 | melody-b | square; the tune the second time |

**Chords from one channel.** A channel can only play one note at a time. Sound 11 fools the ear: the effect “fast
arp” jumps between the four notes in the group (a c e a) so fast that they are heard as the chord A minor. That is
how the old games machines made chords.

**Drums from noise.** Noise has no note, but the pitch decides how bright it is. A low noise that drops sounds like a
bass drum; a bright, short noise like a snare drum.

**The patterns:**

| Pattern | Channel 0 | Channel 1 | Channel 2 | Channel 3 | Flags |
|---|---|---|---|---|---|
| 0 | drums | bass | chords | – | \|: start |
| 1 | drums | bass | melody-a | – | |
| 2 | drums | bass | melody-b | – | |
| 3 | drum-roll | bass | chords | – | :\| end |

The bass and the drums are the same sounds in all the patterns: one sound can be used as many times as you like.
Channel 3 is empty on purpose. The game starts the music with `(music 0 :channels '(0 1 2))`, so the music uses only
three channels, and plays the sound effects with `(sfx 'jump :channel 3)`. Then a jump does not steal the tune.

You do not have to do it that way. With only `(music 0)` and `(sfx 'jump)` the sound effect finds a channel the music is
not playing on just then by itself, and if the music uses all four, it borrows the last one until the sound is
finished. Saying the channels yourself is for when you want to decide which part has to give way.

## sheet-music: music written with notes

Sheet-music has three pieces. In the score editor (F7) you choose a piece with “Piece” at the top left.

**frere-jacques** is “Frère Jacques” as a canon for flute, clarinet, violin and bass, in F major (one ♭) and 4/4. Each
part begins two bars after the one above: the violin an octave higher, the bass an octave lower in the F clef. In the
score you see the same bars come again further down, two bars further to the right for each staff.

**ode-to-joy** is Beethoven's “Ode to Joy” in D major (two ♯) and 4/4, for trumpet, bass and drum. The tune has a dotted
quarter and an eighth at the end of the lines, and in the third line it goes down to an a below the staff, with ledger
lines. The piece repeats, and you see that from the repeat sign at the end.

**little-waltz** is a little waltz in 3/4 and E flat major (three ♭), for violin and bass. The bass plays root, third and
fifth in each bar. In bar 4 there is an a with ♮: it goes outside the key, and the sign holds until the bar line.

The game plays them with their names: `(music 'frere-jacques)`, `(music 'ode-to-joy)` and `(music 'little-waltz)`.

### How the notes become sound

Each time you change the notes, clonsol turns them into sounds and patterns:

- A **pattern** is as many whole bars as fit in 32 sixteenths: two bars in 4/4 and 3/4, four in 2/4.
- Each **staff** becomes one sound in each pattern, on its own channel: the first staff on channel 0, the second on
  channel 1, and so on.
- A **sixteenth** is one note in the sound. A quarter is four equal notes, a half note eight. If the same note comes twice
  in a row, the first one dies away at the end, so you hear two notes.
- The **tempo** becomes the speed of the sound. At tempo 100 a sixteenth lasts 18 ticks, at 120 it is 15.
- The **instrument** chooses the wave: flute is sine, clarinet square, oboe pulse, trumpet narrow pulse, violin sawtooth
  with vibrato, bass triangle and drum a short burst of noise.
- Bars that are exactly alike share a sound. That is why the canon uses 16 sounds, not 28.
- The sounds and patterns get the highest free numbers (in sheet-music sounds 28 to 63 and patterns 45 to 63), so the low
  numbers are free for what you make yourself in F5 and F6. The sounds are called for example “frere-jacques-1”.

Do look at them in the sound editor and the music editor: there you see how the notes became sound. But if you change them
there, it is written over the next time you change the notes. It is the notes you should change.

## Try it yourself

- Open sound 0 in `arcade` and give the notes another effect. Press Z in the game.
- Make a new sound in the sound editor, and play it with `(sfx 5)` in the console.
- Press **All ▾** in the sound editor in `sheet-music`, and see which sounds the notes became.
- Change the instrument of a staff in `sheet-music` and play the piece again.
- Write a tune you already know in a new piece, and play it with `(music 'piece-4)`.
- Write the bass of “Frère Jacques” in the music editor instead: which is easier?
