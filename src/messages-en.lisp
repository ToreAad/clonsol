(in-package #:clonsol.runtime)

;;; Every text the user reads, in English: the same keys as the Norwegian
;;; table in messages.lisp, each with the same FORMAT arguments
;;; (tests/messages-en.lisp checks both). Then what chooses between the two
;;; (design.md, "Language policy").

(defparameter *english-messages*
  '(:welcome-title "clonsol ~A"
    :welcome-line-2 "Connect with SLY on port ~D."
    :welcome-no-slynk "Slynk is turned off."
    :slynk-failed "Slynk could not listen on port ~D (~A). Going on without it."
    :console-hello "Type Lisp and press Enter. Esc switches between the game and the console, Ctrl-R runs the game. Ctrl-O, or the name at the top, opens a game from a list. (help) tells how everything works."
    :welcome-first-start "Welcome to clonsol! The example games are now among your own games: Ctrl-O shows them in a list, and (list-carts) in the console. (load-cart \"pong\") opens one."
    :help-text "The console (F1): type Lisp and press Enter. Up and down bring back what you typed before. Tab completes a name. Ctrl-V pastes text from other programs, Ctrl-L clears the console.
(help 'spr) tells what spr does, and the same for the other functions.
The editors: F2 code, F3 sprites, F4 map, F5 sounds, F6 music, F7 score. Ctrl-Z undoes, Ctrl-Y does it again. Esc closes what is open in an editor (the help, a search, what you have selected), and otherwise goes back to the game.
The game: Ctrl-R runs it, Esc stops it and brings you back here. Ctrl-S saves, and clonsol saves a backup by itself every minute.
Your games: (new-cart \"name\") makes a new one, (load-cart \"name\") opens one, (list-carts) shows them all, (rename-cart \"old\" \"new\") gives one a new name, (delete-cart \"name\") deletes one.
While the game runs: (watch '*score*) shows the value below the game, (unwatch) takes them all away.
Backups: (restore-autosave) brings back the autosave, (list-backups \"name\") shows the backups, (restore-cart \"name\") brings back the newest one (also of a deleted game).
When something goes wrong, a panel comes up with an explanation and some choices. Fix the code (g shows the code, Tab lets you type below the panel, F1 brings up the console, where you can look at the variables in the call), and choose “Try again”, or press r to run only the call that failed again.
In the code editor: Ctrl-Enter runs the form the cursor is in, Ctrl-H shows documentation, Ctrl-Space completes a name, Ctrl-D goes to the definition, Ctrl-T turns code hints on and off.
Click a file name at the top (or press Ctrl-PgUp and Ctrl-PgDn) to change file. “+ New file” (or Ctrl-N) makes a new code file, and a click on ▾ by the file you see renames, moves or deletes it. Ctrl with left or right moves by a word (with Shift you select), Ctrl-Backspace and Ctrl-Delete delete a word. A double click selects a name, a triple click a line. When you search (Ctrl-F), Enter finds the next match and Shift-Enter the one before.
All the game functions (cls, spr, btn, sfx and the others) are in functions.md in ~~/.nix-profile/share/doc/clonsol/, with examples.
The book's tools: sdraw, dtrace, step, ppmx, describe, inspect, documentation, apropos, time, room.
Ctrl-+ and Ctrl-- make the text larger and smaller, F11 fills the screen."
    :no-values "; no values"
    :eval-error "Error: ~A"
    :restart-retry "Try again"
    :restart-retry-form "Try again"
    :restart-skip-frame "Skip this frame"
    :restart-stop-cart "Stop the game"
    :restart-abort "Cancel"
    :restart-continue "Keep running"
    :restart-restart-game "Start the game all over again"
    :restart-new-struct "Use the new definition"
    :restart-reckless-struct "Use the new definition as if it fitted (do not choose this)"
    :restart-retry-call "Call ~A again (when you have defined it)"
    :restart-use-function "Call another function instead (you type which)"
    :restart-retry-variable "Use ~A again (when it has a value)"
    :restart-store-value "Give ~A a value and use it (you type the value)"
    :restart-use-value "Use another value instead (you type it)"
    :restart-return-value "Let the call give a value you type"
    :restart-return-nothing "Let the call give no value"
    :restart-value-prompt "Type the value in the console and press Enter. It is evaluated, so type ' in front of a symbol or a list. Esc goes back to the choices."
    :user-interrupt "You stopped the code with Esc."
    :busy "Working ... press Esc to stop."
    :slow-callback "~A took ~,1F seconds for one frame. A frame should take less than 1/30 of a second."
    ;; Wrong arguments to the runtime API (item 080).
    :not-a-button "~(~S~) is not a button. The buttons are ~{~(~S~)~^, ~}."
    :not-a-player "~S is not a player. The players are 0 and ~D."
    :not-a-note "~A is not a note. A note is a letter from c to b and an octave, like c4, with s, # or b for semitones (cs4, c#4, eb4); - is a rest."
    :note-h-is-b "There is no note H here. The note called H in some countries is b: write ~A instead of ~A."
    :not-a-waveform "~(~S~) is not a waveform. The waveforms are ~{~(~S~)~^, ~}."
    :not-an-effect "~(~S~) is not a note effect. The effects are ~{~(~S~)~^, ~}."
    ;; Explanations of common errors, shown above the original text in the
    ;; restart panel (item 013).
    :explain-undefined-function "There is no function ~A. Is the name spelled right, and is it defined with DEFUN? If the list was meant as data and not a function call, put a ' in front of it."
    :explain-unbound-variable "The variable ~A has no value. Is the name spelled right? If you meant the symbol itself, write '~A."
    :explain-did-you-mean "Did you mean ~{~A~^ or ~}?"
    :explain-argument-count "~A got the wrong number of arguments (~D)."
    :explain-argument-count-unknown "A function got the wrong number of arguments (~D)."
    :explain-lambda-list "It takes the arguments ~A."
    :explain-list-expected "~A only works on lists, but got ~A. Functions such as FIRST, REST, CAR and CDR need a list."
    :explain-type-error "The value ~A is not ~A."
    :explain-symbol-not-number "A symbol is not a number. Did you forget to evaluate something first, or put a ' in front of something that should be evaluated?"
    :explain-file-missing "The file ~A does not exist."
    :explain-file-error "Could not open the file ~A. Perhaps the directory it should be in does not exist."
    :explain-file-system-error "Could not use the file ~A: ~A."
    :explain-system-error "The computer could not do that: ~A."
    :explain-decoding-error "The file is not text (UTF-8), so Lisp cannot read it as text. Perhaps it is a picture, a sound or a program?"
    :errno-no-space "the disk is full" :errno-access "you are not allowed to use that file or directory"
    :errno-read-only "the disk can only be read, not written" :errno-directory "it is a directory, not a file"
    :errno-missing "the file or directory does not exist" :errno-other "the system answered “~A”"
    :explain-file-hint "A file name without a directory, like \"~A\", reads and writes in the directory ~A."
    :explain-package-lock "The name ~A belongs to ~A and cannot be defined again. Give your own function another name, for example ~A. Do not choose to ignore the lock or unlock the package: that changes ~2:*~A for all of clonsol."
    :explain-struct-redefinition "You have changed (defstruct ~A ...), so the structure has other fields than before. Choose “Use the new definition”. Values made with the old definition cannot be used afterwards, so make new ones, for example with (init), or start the game all over again with (reset-cart). Do not choose “as if it fitted”: the functions then read the wrong fields of the values."
    :explain-old-structure "This ~A was made before you changed the defstruct, and cannot be used any more.~@[ It is in ~A.~] Make a new one with the new definition, for example with (init), or start the game all over again."
    :explain-struct-redefinition-cart "You have changed (defstruct ~A ...), so the structure has other fields than before, and the values the game has already made do not fit the new one. Choose “Start the game all over again”: the game then forgets everything it remembers and makes new values with the new definition. Do not choose “as if it fitted”: the functions then read the wrong fields of the values."
    :explain-old-structure-cart "This ~A was made before you changed the defstruct, and cannot be used any more.~@[ It is in ~A.~] Choose “Start the game all over again”, and the game makes new values with the new definition."
    :explain-package-lock-other "This would change ~A, which is locked. Choose Cancel."
    :explain-division-by-zero "You divided by zero, and that cannot be done. Check the number you divide by."
    :explain-reader-error "Lisp could not read the text. Check that the parentheses are right: every ( needs its ), and every \" needs another \"."
    :explain-reader-package "There is no package ~(~A~). A colon in a name, as in ~:*~(~A~):name, means “the name in the package ~:*~(~A~)”. Take the colon away if you only meant to write a name."
    :explain-stack-exhausted "The stack is full: a function called itself again and again without stopping. A recursive function needs a case that answers without calling itself, and the argument must come closer to that case with every call."
    :explain-heap-exhausted "The memory is full. Perhaps a list grows without stopping, or something is far too large."
    :explain-user-interrupt "The code was stopped in the middle of its work. Choose “Keep running” to let it go on, or stop it."
    :explain-read-interrupt "The code was waiting for you to type a line in the console (with READ-LINE, READ or Y-OR-N-P). Choose “Keep running” to type the line and press Enter, or stop the code."
    :explain-index "The index ~A is outside: there are ~D elements, so the index must be from 0 to ~D. The first element has index 0, so the last has one less than the count."
    :explain-index-empty "The index ~A is outside: there are no elements, so there is no index to use."
    :explain-bounding-indices "Start ~D~@[ and end ~D~] do not fit a sequence with ~D elements. Start and end must be from 0 to ~:*~D, and start cannot be greater than end."
    :explain-parse-integer "PARSE-INTEGER found no integer in the text. The text may only have digits, perhaps with - in front, like \"42\" or \"-7\". With :junk-allowed t it gives NIL instead of an error."
    :explain-end-of-file "There was nothing more to read in ~A. READ-LINE and READ give an error when they come to the end; (read-line s nil) gives NIL there instead, so the loop can stop when it gets NIL."
    :explain-the-file "the file ~A" :explain-the-text "the text"
    :note-undefined-function "~:[The code~;~:*~A~] calls ~A, which is not defined yet."
    :note-undefined-variable "~:[The code~;~:*~A~] uses the variable ~A, which is not defined yet."
    :note-warning "The compiler sees that ~:[the code~;~:*~A~] will probably give an error when it runs:"
    :note-style-warning "The compiler has a remark about ~:[the code~;~:*~A~]:"
    :note-in-file "In ~A: ~A"
    :type-natural "an integer that is not negative" :type-integer-range "an integer from ~D to ~D"
    :type-number "a number" :type-integer "an integer" :type-list "a list" :type-cons "a list that is not empty"
    :type-string "a string" :type-symbol "a symbol" :type-character "a character"
    :type-function "a function" :type-sequence "a sequence (list, vector or string)"
    :type-vector "a vector" :type-string-designator "a string or a symbol" :type-array "an array" :type-other "of type ~A"
    :inspect-heading "Inspector (level ~D)"
    :inspect-help "Arrow keys and Enter: go into a part. Backspace: back. s: give the part a new value. x: evaluate something with *inspected*, i: look at the answer. e: a list as elements or cons cells. PageDown and PageUp: more parts. Esc: close."
    :inspect-cannot-set "~A cannot be changed here."
    :inspect-was-set "~A is now ~A."
    :inspect-result "⇒ ~A   (i shows the answer)"
    :inspect-set-prompt "New value for ~A: "
    :inspect-eval-prompt "Evaluate (*inspected* is the value you are looking at): "
    :inspect-unreadable-form "Could not read what you typed. Check the parentheses."
    :inspect-abandoned "The evaluation was cancelled."
    :inspect-list "A list with ~D elements"
    :watch-unreadable "(cannot be read here)"
    :watch-too-slow "(took too long, so it is not shown any more: watch it again)"
    :watch-error "(error: ~A)"
    :inspect-after "… and ~D more (PageDown shows the next)"
    :inspect-before "… ~D before these (PageUp shows the previous)"
    :inspect-cons "A cons cell: ~A"
    :inspect-symbol "The symbol ~A"
    :inspect-name "name" :inspect-package "package" :inspect-value "value" :inspect-function "function"
    :inspect-plist "property list" :inspect-no-value "(no value)" :inspect-no-function "(no function)"
    :inspect-hash-table "A hash table with ~D elements (test ~(~A~))"
    :inspect-vector "A vector with ~D elements"
    :inspect-string "A string with ~D characters"
    :inspect-structure "A structure of type ~A"
    :inspect-instance "An object of class ~A"
    :inspect-array "An array with ~A cells"
    :inspect-function-title "The function ~A"
    :inspect-anonymous "without a name (a lambda)"
    :inspect-arguments "arguments" :inspect-no-arguments "(no arguments)"
    :inspect-closed-over "value it remembers ~D"
    :inspect-integer "An integer" :inspect-ratio "A ratio: ~D divided by ~D"
    :inspect-float "A decimal number" :inspect-number "A number"
    :inspect-character "The character ~A (code ~D)"
    :inspect-other "A value of type ~A"
    :inspect-unreadable "(cannot be read)"
    :tab-console "Console" :tab-code "Code" :tab-sprites "Sprites" :tab-map "Map"
    :tab-sfx "Sounds" :tab-music "Music" :tab-score "Score" :run-button "Run"
    :undo-button "Undo" :redo-button "Redo" :save-button "Save" :stop-game-button "■ Stop"
    :web-started "Open this link in the browser on the phone (on the same network), or scan the code below. The link is secret: whoever has it can change the game. (web-stop) stops.
~A"
    :web-started-proxied "Open this link in the browser on the phone, or scan the code below. The link is secret: whoever has it can change the game. (web-stop) stops.
~A"
    :web-started-owner "Open this link in the browser on the phone (with Tailscale), or scan the code below. Only you, logged in to Tailscale, get in. (web-stop) stops.
~A"
    :web-not-owner "The editors here are only for the owner of the computer in Tailscale."
    :web-no-token "The link lacks its key. Use the whole link shown in clonsol's console."
    :web-already "The editors are already shown in the browser: ~A"
    :web-stopped "The editors are no longer shown in the browser."
    :web-port-taken "Could not listen on port ~D (~A)."
    :web-pick-editor "Choose an editor at the top. The console and the code cannot be used from the phone."
    :web-held "The computer is waiting for an answer in its window. The phone can be used again when it is given."
    :web-connecting "Connecting to clonsol …"
    :web-lost "Lost the connection to clonsol. Trying again …"
    :web-sound-choices "Sound on the phone and the computer/Sound only on the phone/Sound only on the computer"
    :web-button-names "Buttons/Keyboard/Larger text/Smaller text"
    :player-error-load "The game could not be started:"
    :web-player-missing "Could not find the web page player. It comes with clonsol when clonsol is installed with Nix (CLONSOL_WEB_PLAYER_DIR points to it)."
    :web-export-byline "by ~A"
    :web-export-loading "Loading …"
    :web-export-licenses "Licences" :web-export-close "Close" :licenses-file "LICENCES"
    :web-export-start "Press a key, or here, to start"
    :web-export-unsaved "The game has changes that are not saved. The web page gets the game as it is saved; press Ctrl-S first if you want the changes in it."
    :web-exported "The web page is made: ~A"
    :player-error-callback "Error in ~A:"
    :player-no-name "Could not find the name of the game in the first line of the .cart file."
    :undone "Undid “~A”. Ctrl-Y does it again." :redone "Did “~A” again."
    :nothing-to-undo "There is nothing to undo." :nothing-to-redo "There is nothing to do again."
    :editor-help-common "Ctrl-Z or ↩          undoes the last thing you did (as many times as you like)
Ctrl-Y or ↪          does again what you undid (also Ctrl-Shift-Z)
Ctrl-S               saves the game
F1 to F7             switch between the console and the editors
Ctrl-R or ▶          runs the game
Ctrl-O               shows your games, so you can open another or make a new one
F12 or ?             shows the keys (? where it is not typed)
Esc                  closes what is open (this help, a search, a name you are typing,
                     what you have selected); with nothing open, Esc goes back to the game"
    :code-help "The keys in the code editor (F12 or Esc closes)
Ctrl-Enter           evaluates the form the cursor is in, and shows the answer by it;
                     if you have selected something, only that. What the code prints
                     is shown below the code, or in the console beside it
Ctrl-Shift-Enter     evaluates the whole file
Ctrl-I               indents the form the cursor is in
Ctrl-Space           completes the name you are typing
Ctrl-H               shows what the function at the cursor does
Ctrl-D               goes to where the function is defined
Ctrl-F               searches (Enter finds the next, Shift-Enter the one before)
Ctrl-T               turns the code hints on and off
Ctrl-A               selects everything
Ctrl-C, Ctrl-X, Ctrl-V  copy, cut and paste (also from other programs)
Ctrl-PageUp and Ctrl-PageDown  change file; a click on the file name at the top does too
Ctrl-N               makes a new code file, as “+ New file” after the file names does
▾ by the file name   click to rename the file, move it or delete it;
                     the files are loaded in the order they stand in, from the left
Ctrl-Left and Ctrl-Right  move by a word (with Shift you select)
Ctrl-Backspace and Ctrl-Delete  delete a word
Ctrl-Home and Ctrl-End  go to the beginning and the end of the file
double click         selects a name; a triple click selects a line
Ctrl-S               saves, and Ctrl-R runs the game
F9 and F10           in a wide window: run the game beside the code (and stop it),
                     and run one frame of it
F8                   gives the keys to the console, the game or the code; a click does too"
    :console-help "The keys in the console (F12 or Esc closes)
Enter                evaluates what you have typed, when the parentheses match
Up and Down          bring back what you typed before
Tab and Ctrl-Space   complete the name you are typing
PageUp and PageDown  scroll through what is above
Ctrl-V               pastes text from other programs
Ctrl-L               clears the console (what you are typing stays)
(help)               tells how everything works, (help 'spr) what spr does"
    :sprite-help "The keys in the sprite editor (? or Esc closes)
p f l r c i s        pencil, fill, line, rectangle, circle, picker, select
the mouse            draws with the tool; click the palette to choose a colour
the sheet            all the sprites, 16 in each row as in the game: click to
                     draw one; scroll with the wheel, by dragging or in the bar
the checks           colour 0, which is transparent in the game
Grid                 lines between the pixels
the arrows           the sprite next to this one
right mouse button   takes the colour under the mouse, with any tool
Shift                fills the rectangle or the circle (as “Filled”)
h and v              mirror sideways and upside down (the selection, or the sprite)
t                    turns a quarter
Shift and the arrows shift the pixels
Ctrl-C               copies the selection, or the whole sprite
Ctrl-X               cuts: copies and empties
Ctrl-V               pastes: press where it should go (or it goes in the selection)
Delete               empties the selection, or the whole sprite
the buttons          do the same as the keys, so you can use a pen"
    :map-help "The keys in the map editor (? or Esc closes)
p e f i s            place, erase, fill, picker, select
the mouse            uses the tool; click the sprites on the right to choose one
drag in the sprites  chooses several, which “Place” puts down at once (a stamp);
                     when you drag with “Place”, they go side by side
drag with the picker takes a piece of the map as a stamp
right mouse button   erases with “Place” and the eraser, else moves the map
middle mouse button  moves the map as you drag (so do Space and the
                     left button, and two fingers on the phone)
the bars             show where in the map you are; drag them to move
the arrows           move the map (with Shift: 8 tiles at a time)
the mouse wheel      moves the map up and down, with Shift sideways, with Ctrl
                     zooms it
g                    grid on and off
Screens              a line at every 16th tile: as much as one screen shows
Ctrl-C and Ctrl-V    copy the selection and make it the stamp, which you put down
                     where you press
Ctrl-X               cuts: copies and empties the selection
Delete               empties the selection"
    :sfx-help "The keys in the sound editor (? or Esc closes)
Z to M               the piano keys from C upwards (S D G H J are the black ones)
Q to I               the octave above (2 3 5 6 7 are the black ones)
PgUp and PgDn        the octave the piano keys play in
Space                plays the sound (and stops it)
Tab                  switches between bars and table
Left and Right       previous and next note (in the table: column)
Up and Down          the note up and down (in the table: previous and next note)
Home and End         the first note, and just after the last
0 to 9               in the table: write the number in the column
Delete               deletes the note (Backspace: the note before)
Ctrl-Left/Right      previous and next sound
Ctrl-C and Ctrl-V    copy and paste the whole sound
the list on the left the game's sounds; press one to open it
All ▾                shows all the 64 sounds, also the empty ones
the mouse            draws the bars: note, volume, wave and effect;
                     the colour is the wave (see the buttons), the lines are each C
the piano below      writes the note; drag along it to listen without writing
the buttons          do the same as the keys, so you can use a pen"
    :music-help "The keys in the music editor (? or Esc closes)
Left and Right       previous and next pattern
Up and Down          previous and next channel
PgUp and PgDn        the sound in the channel up and down
Delete               takes the sound out of the channel
Enter                opens the sound in the sound editor
Space                plays the music from the pattern (and stops it)
m and o              mute the channel, play only the channel (solo)
f                    follows the music while it plays
l, e and x           the pattern starts the loop, ends the loop, stops the music
Ctrl-C and Ctrl-V    copy and paste the pattern
All ▾                shows all the 64 sounds; press one to put
                     it in the channel and hear it
the list of sounds   press a sound to hear it, and drag it to the channel
                     that should play it (the list is shown in a wide window)
the mouse            chooses the pattern above and the channel below;
                     the buttons do the same as the keys"
    :tool-pencil "Pencil" :tool-fill "Fill" :tool-line "Line" :tool-rectangle "Rectangle"
    :tool-circle "Circle" :tool-picker "Picker" :tool-select "Select" :tool-move "Move"
    :tool-tooltip "~A (key ~A)"
    :flag-tooltip "Flag ~D of the sprite"
    :tool-place "Place" :tool-erase "Eraser"
    :change-cut "cut" :change-newline "new line" :change-delete "delete" :change-type "type"
    :not-found "Could not find “~A”."
    :saved "Saved ~A."
    :save-failed "Could not save. ~A What you have changed is not lost: try Ctrl-S again when the problem is fixed."
    :write-failed "Could not write ~A. ~A Nothing is lost: the changes are still here, so try to save again when the problem is fixed."
    :export-not-cart "~A does not end in .cart. Give the file a name like “my-game.cart”."
    :export-into-cart "~A is among the games' own files, and clonsol cannot put a .cart file there. Write only a name, like “my-game.cart”, and it goes in your home directory."
    :search-prompt "Search: ~A   (Enter finds the next, Shift-Enter the previous, Esc or Ctrl-F ends)"
    :code-status "~A   package ~A   line ~D, column ~D   F12 shows the keys"
    :scratch "scratch"
    :code-tab-previous " ‹ " :code-tab-next " › "
    :beside-console-label "Console"
    :beside-play-tooltip "Run the game here, beside the code, or pause it (F9)"
    :beside-step-tooltip "Run one frame of the game and stop there (F10)"
    :beside-restart-tooltip "Start the game again here, with the code as it is now"
    :beside-full-tooltip "Play in the whole window (Esc comes back here)"
    :beside-playing "Esc: pause" :beside-running "Click to play" :beside-paused "Paused"
    :beside-not-started "Press ▶ or F9"
    :code-tab-new " + New file " :code-tab-new-short " + "
    :code-scratch-row "Scratch: no game is open, so what you write here is not saved. Ctrl-O opens or makes a game."
    :file-naming-new "New file: ~A_"
    :file-naming-rename "New name for ~A: ~A_"
    :file-naming-help "Type the name and press Enter. Small letters, digits and hyphens; .lisp is added for you. Esc cancels."
    :file-bad-name "That cannot be the name of a file. Use small letters, digits and hyphens, and begin with a letter."
    :file-reserved "~A is one of the game's own files. Choose another name."
    :file-exists "The game already has a file called ~A."
    :file-on-disk "There is already a file called ~A in the game's directory. Choose another name."
    :file-added "Made ~A. The files are loaded in the order they stand in, from the left."
    :file-renamed "~A is now called ~A."
    :file-moved "Moved ~A. The files are loaded in the order they stand in, from the left."
    :file-deleted "Took ~A out of the game. Ctrl-Z brings it back."
    :change-delete-file "delete ~A"
    :file-menu-rename "Rename" :file-menu-left "◂ Move left" :file-menu-right "▸ Move right"
    :file-menu-delete "Delete the file" :file-menu-new "+ New file"
    :file-menu-status "Choose with the arrows and Enter, or click. Esc closes."
    :change-indent "indent"
    :no-completions "No names begin with “~A”."
    :completions "~{~A~^  ~}"
    :no-symbol "The cursor is not on a name."
    :no-documentation "~A has no documentation."
    :help-bad-topic "~A is not a name. Give help the name of a function, with ' in front, as (help 'spr), or as text, as (help \"spr\"). (help) alone tells how everything works."
    :no-definition "Could not find where this is defined in the game's code."
    :eval-aborted "⇒ cancelled"
    :selection-not-whole "What you have selected is not whole forms: a parenthesis or a quotation mark is missing. Select the whole form, or drop the selection, and Ctrl-Enter evaluates the form the cursor is in."
    :code-output-title "This is what the code printed (it is in the console too, F1). Esc closes."
    :code-output-more "This is what the code printed: the last lines, ~D more are in the console (F1). Esc closes."
    :problem-extra-paren "Line ~D has a ) too many."
    :problem-open-paren "The ( on line ~D, column ~D is never closed."
    :problem-open-string "The string that starts on line ~D, column ~D lacks a \" at the end."
    :problem-open-comment "The comment #| that starts on line ~D, column ~D lacks |# at the end."
    :zoom-label "Zoom" :grid-label "Grid" :flags-label "Flags"
    :zoom-tooltip "How large the map is shown (or Ctrl and the mouse wheel)"
    :map-button-copy "Copy" :map-button-copy-tooltip "Copies the selection (Ctrl-C)"
    :map-button-cut "Cut" :map-button-cut-tooltip "Copies the selection and empties it (Ctrl-X)"
    :map-button-paste "Paste" :map-button-paste-tooltip "What was copied becomes the stamp: press where it should go (Ctrl-V)"
    :stamp-status "stamp ~D×~D"
    :screens-label "Screens" :screens-tooltip "A clearer line at every 16th tile: as much as one screen of the game shows"
    :flags-overlay-tooltip "Show the sprites' flags as dots, to check collision layers"
    :map-overview-label "The whole map" :map-overview-tooltip "Press where you want to see the map; the frame is what you see now"
    :map-status "Map from ~D,~D   sprite ~D   ~A"
    :map-hover "mouse: tile ~D,~D, sprite ~D"
    :map-status-end "? shows the keys"
    :console-status "The console   package ~A   F12 shows the keys"
    :sheet-label "All the sprites" :tiles-label "Side by side"
    :tiles-tooltip "The sprite next to itself: how it looks in a map"
    :block-label "Block" :block-tooltip "How many sprites across and down are shown"
    :sprite-status "Sprite ~D   ~A   colour ~D~@[   ~A~]   ? shows the keys"
    :pixel-hover "x ~D, y ~D, colour ~D" :sprite-hover "pointing at sprite ~D"
    :pixel-grid-tooltip "Lines between the pixels, when they are large enough to see them"
    :filled-label "Filled" :filled-tooltip "Rectangles and circles are filled (or hold Shift)"
    :sprite-button-flip-h "←→ Mirror" :sprite-button-flip-h-tooltip "Mirrors sideways (key h)"
    :sprite-button-flip-v "↑↓ Mirror" :sprite-button-flip-v-tooltip "Mirrors upside down (key v)"
    :sprite-button-turn "Turn" :sprite-button-turn-tooltip "Turns a quarter clockwise (key t)"
    :sprite-button-copy "Copy" :sprite-button-copy-tooltip "Copies the selection, or the whole sprite (Ctrl-C)"
    :sprite-button-cut "Cut" :sprite-button-cut-tooltip "Copies the selection and empties it (Ctrl-X)"
    :sprite-button-paste "Paste" :sprite-button-paste-tooltip "Pastes where you press afterwards (Ctrl-V)"
    :sprite-button-empty "Empty" :sprite-button-empty-tooltip "Makes the selection, or the whole sprite, colour 0 (Delete)"
    :paste-hint "press where it should be pasted, Esc leaves it"
    :change-flag "flag" :change-paste "paste" :change-move "move" :change-shift "shift"
    :change-flip "mirror" :change-rotate "turn"
    :sfx-label "Sound" :speed-label "Speed" :loop-start-label "Loop from" :loop-end-label "to"
    :octave-label "Octave" :volume-label "Volume"
    :speed-tooltip "Ticks per note (120 ticks a second): lower is faster"
    :loop-tooltip "The notes from “from” up to (but not with) “to” are played over and over"
    :octave-tooltip "The octave the piano keys play in (PgUp and PgDn)"
    :play-button "▶ Play" :stop-button "■ Stop"
    :play-tooltip "Play the sound over and over while you change it (Space)"
    :view-bars "Bars" :view-tracker "Table" :view-tooltip "Switch between bars and table (Tab)"
    :wave-names "triangle/sawtooth/square/pulse/narrow pulse/sine/noise"
    :effect-names "none/slide/vibrato/drop/in/out/fast arp/slow arp"
    :change-speed "speed" :change-loop "loop" :change-note "note" :change-sound "note setting"
    :sfx-status "Sound ~D~@[ “~A”~]   note ~D, length ~D~@[   ~A~]   ? shows the keys"
    :sfx-hover "mouse: note ~D: ~A, ~A, volume ~D, effect ~A" :sfx-hover-rest "mouse: note ~D: rest"
    :sfx-band-names "Note/Volume/Wave/Effect"
    :effect-short-names "/slide/vib/drop/in/out/fast/slow"
    :sfx-empty-hint "The sound is empty. Draw the notes here with the mouse, or play them on the piano or the keys Z to M.
Then press ~A to hear it. “~A” shows which of the 64 sounds there are."
    :new-sound "New sound" :new-sound-tooltip "Begin a new sound, on the first free number" :empty-sound "empty"
    :overview-button "All ▾" :overview-tooltip "See all the 64 sounds, and choose one"
    :sfx-overview-status "Press the sound you want to open. Esc closes."
    :song-label "The song" :music-list-tooltip "Press a sound to hear it; drag it to a channel to use it"
    :drop-sound-here "Drag a sound here" :no-sound-here "no sound"
    :music-overview-status "Press the sound channel ~D should play. Esc closes."
    :pattern-label "Pattern" :channel-label "Channel ~D:" :no-sfx "none" :slot-sfx "sound ~D"
    :mute-label "Mute" :solo-label "Solo" :follow-label "Follow"
    :follow-tooltip "Show the pattern that is playing while the music plays (f)"
    :music-play-tooltip "Play the song from this pattern (Space)"
    :flag-loop-start "|: start" :flag-loop-end ":| end" :flag-stop "stop"
    :pattern-flag-tooltip "After a “:| end” pattern the song goes back to the nearest “|: start”; after “stop” it ends"
    :change-slot "sound in a channel" :change-pattern-flag "pattern flag"
    :empty-pattern "Pattern ~D is empty: choose a sound in one of the channels first."
    :wave-label "Wave" :effect-label "Effect"
    :score-default-name "piece-~D"
    :key-major "~A major"
    :major-keys "C♭ G♭ D♭ A♭ E♭ B♭ F C G D A E B F♯ C♯"
    :note-letters "c d e f g a b"
    :note-b-flat "b♭" :note-sharp "~A♯" :note-flat "~A♭" :note-flat-vowel "~A♭"
    :score-label "Piece" :score-new "New piece" :score-delete "Delete piece"
    :score-new-tooltip "Begin a new piece; the game plays it with (music 'piece-N)"
    :score-delete-tooltip "Remove this piece and the sounds and patterns it has made (can be undone)"
    :score-loop "Repeat" :score-loop-tooltip "Play the piece from the start again when it ends"
    :score-play-tooltip "Play the piece from the bar the cursor is in (Space)"
    :score-follow-tooltip "Show the bar that is playing while the piece plays"
    :tempo-label "Tempo" :tempo-tooltip "Quarter notes a minute"
    :key-label "Key" :key-tooltip "The key signature: the letter keys give the notes the key's sharps and flats"
    :time-label "Time" :time-tooltip "The time signature; bars that become too long are cut at the end"
    :score-add-part "+ Instrument"
    :score-add-part-tooltip "Add a staff with a new instrument (up to four); click an instrument's name to change or remove it"
    :score-parts-full "A piece can have four instruments, one for each sound channel. Click the name of one of them to change the instrument or remove it."
    :staff-menu-title "Staff ~D" :staff-menu-new-title "Which instrument?"
    :staff-menu-instrument "Instrument" :staff-menu-clef "Clef" :staff-menu-remove "Remove the staff"
    :staff-menu-status "Choose instrument and clef with the arrows and Enter, or click. Esc closes."
    :dynamic-tooltip "How loud the staff plays, from ppp to ff"
    :length-tooltip "~A: how long the notes you write are, and the note you have hold of (key ~A)"
    :dot-tooltip "Dotted notes are half as long again (key .)"
    :instrument-flute "Flute" :instrument-clarinet "Clarinet" :instrument-oboe "Oboe"
    :instrument-trumpet "Trumpet" :instrument-violin "Violin" :instrument-bass "Bass"
    :instrument-drum "Drum"
    :clef-treble "G clef" :clef-bass "F clef"
    :score-more "More" :score-more-tooltip "Show or hide the rest: name, key, time signature, volume, bars, copy and paste"
    :score-tool-write "Write" :score-tool-write-tooltip "Pencil: click the staves to write a note, and drag it up or down"
    :score-tool-erase "Erase" :score-tool-erase-tooltip "Eraser: click a note, or drag over several, to take them away"
    :score-tool-select "Select" :score-tool-select-tooltip "Select: drag along the staves to select notes to move, copy or delete"
    :score-tool-write-hint "Click the staves or the piano to write."
    :score-tool-erase-hint "Eraser: click a note to take it away."
    :score-tool-select-hint "Select: drag along the staves to select notes."
    :piano-letters "cdefgab"
    :score-empty-hint "Click the staves to write a note, and drag it up or down.
You can also press the piano, or the keys c d e f g a b.
The pictures of notes above choose how long the note is. ▶ Play plays what you have written."
    :sfx-button-delete "Delete" :sfx-button-delete-tooltip "Make the note at the cursor a rest (Delete)"
    :sfx-button-backspace "◂ Delete" :sfx-button-backspace-tooltip "Delete the note before the cursor (Backspace)"
    :sfx-button-copy "Copy" :sfx-button-copy-tooltip "Copy the whole sound (Ctrl-C)"
    :sfx-button-paste "Paste" :sfx-button-paste-tooltip "Paste the sound you copied, over this one (Ctrl-V)"
    :music-button-open "Open sound" :music-button-open-tooltip "Show the channel's sound in the sound editor (Enter)"
    :music-button-empty "Empty" :music-button-empty-tooltip "Take the sound away from the channel (Delete)"
    :music-button-copy "Copy" :music-button-copy-tooltip "Copy the pattern (Ctrl-C)"
    :music-button-paste "Paste" :music-button-paste-tooltip "Paste the pattern you copied, over this one (Ctrl-V)"
    :score-button-rest "Rest" :score-button-rest-tooltip "Write a rest (key 0)"
    :score-button-tie "Tie" :score-button-tie-tooltip "Tie the note to the next, or untie it (key t)"
    :score-button-sharp "♯" :score-button-sharp-tooltip "A semitone up (key +)"
    :score-button-flat "♭" :score-button-flat-tooltip "A semitone down (key -)"
    :score-button-up "▲" :score-button-up-tooltip "One step up (Up)"
    :score-button-down "▼" :score-button-down-tooltip "One step down (Down)"
    :score-button-octave-up "Oct ▲" :score-button-octave-up-tooltip "An octave up (Ctrl-Up)"
    :score-button-octave-down "Oct ▼" :score-button-octave-down-tooltip "An octave down (Ctrl-Down)"
    :score-button-left "◂" :score-button-left-tooltip "Previous note (Left)"
    :score-button-right "▸" :score-button-right-tooltip "Next note (Right)"
    :score-button-delete "Delete" :score-button-delete-tooltip "Make the note a rest (Delete)"
    :score-button-insert-bar "+ Bar" :score-button-insert-bar-tooltip "Put in an empty bar before the cursor (Insert)"
    :score-button-delete-bar "- Bar" :score-button-delete-bar-tooltip "Take away the bar the cursor is in (Ctrl-Delete)"
    :score-button-copy "Copy" :score-button-copy-tooltip "Copy the selection, or the bar (Ctrl-C)"
    :score-button-cut "Cut" :score-button-cut-tooltip "Cut the selection (Ctrl-X)"
    :score-button-paste "Paste" :score-button-paste-tooltip "Paste what you copied, from the cursor on (Ctrl-V)"
    :note-length-names "whole note/half note/quarter note/eighth note/sixteenth note"
    :score-status "~A, bar ~D, beat ~A: ~A"
    :score-game "In the game: (music '~A)"
    :dotted "dotted ~A"
    :score-pause "rest" :score-tied "tied to the next"
    :score-sfx-full "There is no room for all the sounds the notes need (there are only 64). Make the piece shorter, or delete sounds you do not use."
    :score-patterns-full "There is no room for all the patterns the notes need (there are only 64). Make the piece shorter, or delete patterns you do not use."
    :change-score "notes"
    :score-rename "Name" :score-rename-tooltip "Give the piece a new name (the one the game uses in music)"
    :score-naming "New name for the piece: ~A_   (Enter saves, Esc or “Name” again cancels)"
    :score-bad-name "“~A” cannot be a name: use small letters, digits and hyphens, and begin with a letter."
    :score-name-taken "Another piece is already called “~A”."
    :score-renamed "The piece is now called “~A”. Remember to change the name in the code too: (music '~:*~A)."
    :score-out-of-range "Some of the notes would have ended up outside the notes clonsol can play, so nothing was moved."
    :score-selected "Selected: bar ~D to ~D, ~D staff/staves. Up/Down, + and - move, Del deletes, Ctrl-C/X/V copy, cut and paste."
    :score-room "Free: ~D sounds, ~D patterns."
    :help-hint "? shows the keys."
    :score-help "How to write notes (? or Esc closes)
the mouse         a grey note shows what you write: click to write it,
                  and drag a note up or down to move it
Write, Erase,     pencil, eraser (click a note, or drag over several) and
Select            select (drag along the staves)
the piano         writes the note you press, where the blue box is
+ Instrument      adds a staff with a new instrument (up to four)
the name ▾        to the left of a staff: click to change instrument
                  or clef, or to remove the staff
More              shows the rest: name, key, time signature, volume, bars,
                  copy and paste

The keys
c d e f g a b     write the note, with the key's ♯ and ♭
1 2 4 8 6         whole, half, quarter, eighth, sixteenth
.                 dotted           0   rest          t   tie
+ and -           a semitone up and down
Up and Down       one step up and down (with Ctrl: an octave)
                  (just after a note they are for it, else for the one at the cursor)
Left and Right    previous and next note (with Ctrl: bar)
PgUp and PgDn     the staff above and below
Home and End      the first and the last bar
Shift and arrows  select a passage (with Ctrl: whole bars, PgUp/PgDn: more staves)
Ctrl-C, X and V   copy, cut and paste
Delete            deletes (Backspace: the note before)
Insert, Ctrl-Del  put in or take away a bar
Space             plays from the bar the cursor is in"
    :score-nothing-to-play "Write some notes first, so the piece has something to play."
    :music-status "Pattern ~D, channel ~D   ? shows the keys"
    :sdraw-loop-intro "Type any Lisp expression, or (ABORT) to exit."
    :sdraw-result "Result: ~S"
    :scrawl-help "Crawl through the structure: A takes the CAR, D takes the CDR, B goes back up, S goes to the start, Q quits."
    :scrawl-atom "~A is not a cons cell, so it has neither a CAR nor a CDR."
    :dtrace-enter "----Enter ~A" :dtrace-macro-enter "----Enter ~A macro"
    :dtrace-returned "\\--~A returned" :dtrace-expanded "\\--~A expanded to" :dtrace-form "Form"
    :dtrace-undefined "~S is neither a function nor a macro, so it cannot be traced."
    :dtrace-special "~S is a special operator and cannot be traced."
    :ppmx-expansion "Macro expansion:" :ppmx-first "First step of expansion:" :ppmx-final "Final expansion:"
    :step-help "Commands: n (or Enter) goes to the next step, s takes the whole call in one step, u goes out of the call, f goes on without stopping, q cancels."
    :ed-not-cart-file "~A is not one of the game's code files."
    :ed-no-definition "Could not find the definition of ~A, neither in the game's code nor in the console."
    :dribble-started "Now recording in the file ~A" :dribble-finished "Finished recording in the file ~A"
    :dribble-file-header ";Recording in ~A" :dribble-file-started ";The recording started ~A:"
    :no-frame-selected "Choose a call in the call stack in the panel first."
    :cannot-return-from-frame "Cannot return from this call (it is not compiled for debugging)."
    :cannot-restart-frame "Cannot run this call again (it is not compiled for debugging)."
    :cannot-restart-system-frame "Only calls of functions you have written yourself can be run again. Choose one of them in the call stack."
    :cannot-restart-frame-arguments "Cannot run this call again: Lisp no longer remembers which arguments it got."
    :gc-done "The garbage collection is done. About ~:D bytes were freed."
    :hints-on "Code hints are on: when you save, clonsol looks for code that is hard to read. Ctrl-T turns them off."
    :hints-off "Code hints are off."
    :hints-unavailable "Could not find clint, so the code hints do not work."
    :hint-long-function "Hint: This function is ~@[~D lines ~]long. Perhaps a part of it can be a function of its own, with a name that says what it does?"
    :hint-nesting "Hint: There are many forms inside each other here~@[ (~D levels)~]. Try to make the innermost part a function of its own, or give a part a name with LET."
    :hint-dense-branch "Hint: This branch does a lot. Perhaps it can be a function of its own?"
    :hint-call-chain "Hint: Many calls inside each other in one expression. Give some of the results a name with LET, and it is easier to read."
    :hint-duplicate "Hint: ~@[~(~A~) ~]is defined more than once, and only the last definition counts."
    :code-changed-outside "The code was changed from outside (in Emacs, perhaps); here is the new code."
    :panel-title "Something went wrong"
    :panel-restarts "Choose what should happen:"
    :panel-frames "The call stack (the last call first):"
    :panel-more-restarts "More choices:"
    :panel-more-frames "… and ~D more calls in clonsol and Lisp itself (Enter shows them)"
    :panel-hide-frames "Hide the calls in clonsol and Lisp"
    :panel-help-panel "A number or Enter chooses, the arrow keys move, Enter on a variable shows what is in it, g shows the call's code, r runs the call again. Tab: type below. F1: the console. Esc: stop."
    :no-frame-source "Could not find the code of this call in your game. Choose one of your own calls in the call stack."
    :local-unavailable "Lisp no longer has the value of this variable here in the call."
    :local-unavailable-short "(not available)"
    :locals-more "… and ~D more"
    :panel-help-console "The console evaluates inside your function where it went wrong (or the call you have chosen), so the name of a variable shows what is in it. F2: the code. Esc or Tab: back to the choices."
    :panel-help-code "You are typing in the code. Ctrl-Enter evaluates the form you have fixed. F1: the console, where you can look at the variables in the call. Esc: back to the choices."
    :panel-help-editor "You are working below the panel. F1: the console, F2: the code. Esc: back to the choices."
    :panel-help-value "Type the value in the console and press Enter. Esc: back to the choices."
    :callback-error "Error~@[ in ~A~]: ~A"
    :cart-stopped "The game was stopped."
    :bad-cart-name "~S cannot be the name of a game. Use small letters, digits and hyphens, and begin with a letter."
    :no-such-cart "Could not find a game called ~A."
    :cart-exists "There is already a game called ~A."
    :missing-file "The game lacks the file ~A."
    :unreadable-file "Could not read ~A: ~A"
    :unsafe-data "~A holds something other than data (lists, numbers, strings and symbols)."
    :no-cart "No game is open. Use (load-cart \"name\") or (new-cart \"name\")."
    :default-game-name "my-game"
    :bundle-bad-name "This .cart file would make the file “~A”, and clonsol does not accept that: the file names in a game cannot have directories in them or begin with a dot."
    :bundle-no-files "~A is not a .cart file from clonsol: it lacks the lines “;;; ---- filename ----” that keep the files of the game apart."
    :bundle-no-metadata "~A lacks the file cart.lisp, which all games have. Perhaps the .cart file is damaged or not made by clonsol?"
    :import-missing "Could not find the file ~A. A name without a directory, like “my-game.cart”, is looked for in your home directory."
    :import-directory "~A is a directory, not a .cart file. Write the name of the .cart file inside it too."
    :import-not-text "~A is not text, so it cannot be a .cart file. Perhaps it is a picture, a sound or a program?"
    :import-needs-name "The file is called “~A”, and that cannot be the name of a game (small letters, digits and hyphens). Give the game a name yourself, as the second argument: (import-cart ~S \"~A\")."
    :code-unreadable "Could not read ~A~@[ on line ~D~]. ~A"
    :code-not-compiled "Lisp could not compile the file; see the messages above."
    :bad-sfx "The sounds or the music in the game cannot be used: ~A"
    :bad-score "The notes in the game (score.lisp) cannot be used: ~A"
    :no-such-pattern "There is no music that starts at pattern ~S."
    :sfx-bank-full "There is no room for more sounds (64)."
    :pattern-bank-full "There is no room for more patterns (64)."
    :no-such-sfx "There is no sound ~S."
    :no-such-channel "~S is not a sound channel. The channels are 0, 1, 2 and 3."
    :waveform-out-of-range "There is no waveform ~S. The waveforms are the numbers 0 to 6, or :triangle, :sawtooth, :square, :pulse, :narrow-pulse, :sine and :noise."
    :note-out-of-range "~(~A~) is outside the notes clonsol can play. They go from c2 to ds7."
    :note-without-octave "~(~A~) is not a note: after the letter (and s, # or b) comes the octave, a number from 2 to 7, as in c4, cs4 or eb4."
    :bad-note-options "~(~S~) is not a note. After the note only :wave, :volume and :effect can come, each with a value, as in (c4 :wave :sine :volume 7)."
    :sound-setting-not-number "~(~S~) should be a number, but is ~S."
    :bad-sfx-loop "~S is not loop points. Write (start end), as (0 8)."
    :bad-sfx-notes "~S is not a list of notes."
    :autosave-found "There is a newer autosave of ~A in the backups. (restore-autosave) brings it back."
    :autosave-restored "The autosave of ~A is brought back. It is not saved yet: Ctrl-S saves it."
    :no-autosave "There is no autosave of ~A."
    :no-backups "There are no backups of ~A."
    :no-such-backup "There is no backup called ~A of ~A. (list-backups \"~:*~A\") shows them."
    :cart-restored "~A is brought back from the backup ~A."
    :cart-deleted "The game ~A is moved to the backups. (restore-cart \"~:*~A\") brings it back."
    :autosave-failed "The autosave failed: ~A"
    :internal-error-intro "Something went wrong in clonsol itself, not in your code."
    :internal-error "Something went wrong in clonsol itself, not in your code. The console goes on. (~A)"
    :window-title "clonsol"
    :window-title-cart "clonsol – ~A~:[~; •~]"
    :no-game-open "no game"
    :games-title "Your games"
    :games-new "New game"
    :games-examples "Examples:"
    :games-help "Choose a game with the arrows and Enter, or click it. Esc or Ctrl-O closes."
    :games-naming "+ New game: ~A_"
    :games-naming-help "Type the name of the new game and press Enter. Small letters, digits and hyphens, and begin with a letter. Esc cancels."
    :games-bad-name "That cannot be the name of a game. Use small letters, digits and hyphens, and begin with a letter."
    :games-opened "Opened ~A."
    :games-made "Made and opened ~A."
    :games-failed "Could not open the game: ~A"
    :language-saved "clonsol is in English from the next time you start it."
    :language-unknown "~S is not a language clonsol has. Write (use-language :no) for Norwegian or (use-language :en) for English."
    :startup-failed "clonsol could not start: ~A"
    :selftest-title "clonsol self-test")
  "Message keys and their English texts.")

(defparameter *english-descriptions*
  '(;; Graphics
    :cls "Clears the whole screen with the colour (0, black, if you leave it out)."
    :pset "Draws one pixel at x, y."
    :pget "The colour the pixel x, y has now. Outside the screen the answer is 0."
    :line "Draws a line from x0, y0 to x1, y1."
    :rect "Draws the edge of a rectangle with corners at x0, y0 and x1, y1."
    :rectfill "Draws a filled rectangle with corners at x0, y0 and x1, y1."
    :circ "Draws the edge of a circle with its centre at x, y and radius r."
    :circfill "Draws a filled circle with its centre at x, y and radius r."
    :color "Changes the draw colour, the one used when you give no colour."
    :camera "Moves everything you draw afterwards x pixels left and y pixels up. (camera) puts the camera back."
    :clip "Draw only inside the rectangle that begins at x, y. (clip) lets you draw everywhere again."
    :pal "Draw the colour “from” as the colour “to”. (pal) puts all the colours back."
    :palt "Decides which colour is transparent in the sprites. (palt) puts everything back, so only colour 0 is transparent."
    ;; Text
    :text "Writes a string, a number or a symbol with its top left corner at x, y. With a width, long lines are broken between the words."
    :text-width "How many pixels wide the text is when TEXT writes it."
    ;; Sprites and map
    :spr "Draws sprite n with its top left corner at x, y. :w and :h draw several sprites as one, :flip-x and :flip-y mirror it."
    :sspr "Draws a piece of the sprite sheet on the screen, and can stretch it to another size with :dw and :dh."
    :sget "The colour of the pixel x, y in the sprite sheet."
    :sset "Changes the colour of the pixel x, y in the sprite sheet."
    :fget "True if sprite n has the flag (0 to 7). Without a flag: all eight flags as one number."
    :fset "Turns a flag of sprite n on or off: (fset 16 0 t) turns flag 0 on."
    :mget "The sprite in tile x, y of the map. Tiles count in tiles, not pixels."
    :mset "Puts sprite n in tile x, y of the map. Sprite 0 empties the tile."
    :tilemap "Draws a piece of the map: w by h tiles from tile cx, cy, with its top left corner at x, y on the screen."
    ;; Input
    :btn "True as long as the button (:left :right :up :down :a or :b) is held down. Use it to walk and run."
    :btnp "True in the frame the button is pressed, and then again now and then while it is held. Use it to jump and shoot."
    :mouse-x "Where the mouse is on the screen, across, in pixels."
    :mouse-y "Where the mouse is on the screen, down, in pixels."
    :mouse-button "True while the mouse button is held down: 1 is left, 2 is middle and 3 is right."
    :mouse-buttonp "True in the frame the mouse button is pressed, also when you only tap the touchpad quickly. Use it to click."
    ;; Sound
    :sfx "Plays a sound: a number from 0 to 63, or the name from defsfx. :loop t plays it over and over."
    :sfx-stop "Stops the sound on the channel, or all the sounds."
    :music "Plays a song: the name from defsong, or the pattern it begins with. :fade brings it in gradually."
    :music-stop "Stops the music, or lets it fade out over :fade milliseconds."
    :sound "Like defsfx, but the notes are a list that is evaluated. Remember ' in front of the name."
    :defsfx "Makes a sound with a name from the notes written out, as (defsfx jump (:speed 2) c4 g4)."
    :song "Like defsong, but the patterns are a list that is evaluated. Remember ' in front of the name."
    :defsong "Makes a song with a name from patterns, where each pattern is one sound for each channel."
    :transpose "The same tune moved up so many semitones, or down with a negative number. 12 is an octave."
    :repeat-notes "The tune played so many times in a row."
    :sfx-code "The defsfx form that makes a sound from the sound editor, so you can copy it into the code."
    ;; Time
    :frame-count "How many frames have been drawn since the game started. There are 30 frames a second."
    :seconds "How many seconds the game has run, as a decimal number."
    ;; Errors
    :retry "The choice “Try again” in the panel when something goes wrong: run what failed once more."
    :skip-frame "The choice “Skip this frame” in the panel when something goes wrong: go on to the next frame."
    :*errors-to-sly* "When it is true and Emacs is connected, errors go to Emacs instead of the panel."
    ;; Console commands
    :new-cart "Makes a new game with the name, saves it and opens it."
    :load-cart "Opens the game with the name. An example game is copied to your own games the first time."
    :save-cart "Saves the open game (the same as Ctrl-S)."
    :run-cart "Runs the game from the beginning (the same as Ctrl-R)."
    :stop-cart "Stops the game (the same as Esc). The variables keep their values."
    :reload-cart "Reads the code again, but the variables keep their values."
    :reset-cart "Forgets everything the game remembers, reads the code again and starts the game all over again."
    :list-carts "Shows the names of all your games and the example games."
    :export-cart "Packs the game into one .cart file in your home directory."
    :import-cart "Unpacks a game from a .cart file. Open it afterwards with load-cart."
    :export-web "Makes a web page that plays the game in any browser: a directory for a web site, or with :single-file t one .html file that can also be opened straight from the disk."
    :restore-autosave "Brings back the autosave of the open game. Ctrl-S saves it."
    :list-backups "Shows the backups of the game with the name, the newest first."
    :restore-cart "Brings back a game from the newest backup, or from the one you name. Also a game you have deleted."
    :delete-cart "Deletes the game with the name by moving it to the backups, so restore-cart can bring it back."
    :rename-cart "Gives a game a new name. The old one stays among the backups."
    :watch "Shows the value of a form below the game while it runs, for example (watch '*score*)."
    :web-start "Shows the editors in the browser on a phone or tablet on the same network, so you can draw and write music with a pen. The link is in the console."
    :web-stop "Stops showing the editors in the browser."
    :unwatch "Stops showing the value of the form, or of all the forms with no argument."
    :use-language "Chooses the language clonsol speaks from the next time you start it: (use-language :no) for Norwegian, (use-language :en) for English."
    :help "A short overview of keys, editors and commands. With a name, as (help 'spr), it tells what that does."
    :main "Starts clonsol. You do not use it yourself: clonsol runs it when the program starts."
    :version "Which version of clonsol this is."
    ;; The book's tools
    :sdraw "Draws a list as boxes and arrows, the way the book shows cons cells."
    :sdraw-loop "A REPL that also draws each answer with sdraw. (abort) ends it."
    :scrawl "Crawl around in a list: take the CAR or the CDR again and again, go back or start over."
    :dtrace "Shows each call to the functions you name: the arguments in and the values out."
    :duntrace "Stops showing the calls to the functions you name, or to all."
    :ppmx "Shows what a macro turns into: the first step and the whole expansion."
    :return-from-frame "Returns the value from the call you have chosen in the panel, and the program goes on as if the call had answered it."
    :restart-frame "Runs the call you have chosen in the panel again, with the same arguments and the function as it is now. The program goes on from there."
    :*inspected* "The value the inspector shows, or showed last. (setf (point-x *inspected*) 3) changes it."
    :gc "Cleans up the memory now (garbage collection) and tells about how much was freed.")
  "An English description of each exported symbol, as *NORWEGIAN-DESCRIPTIONS*.")

;;; The language in use. A program made for one language starts in it
;;; (*DEFAULT-LANGUAGE*, which build.lisp sets); settings.lisp has what can
;;; choose another.

(defparameter *languages*
  '((:no *norwegian-messages* *norwegian-descriptions* "nb")
    (:en *english-messages* *english-descriptions* "en"))
  "Each language, the variables with its texts, and its name in HTML.")

(defvar *default-language* :no "The language this clonsol was made for: :no or :en.")

(defvar *language* :no "The language of *MESSAGES* and *DESCRIPTIONS*.")

(defun language-named (name)
  "The language NAME stands for, or nil: a keyword or a string such as \"en\",
or its name in HTML."
  (and (or (stringp name) (symbolp name))
       (car (find-if (lambda (language)
                       (or (string-equal name (first language)) (string-equal name (fourth language))))
                     *languages*))))

(defun language-code (&optional (language *language*))
  "LANGUAGE as HTML's lang attribute has it."
  (fourth (assoc language *languages*)))

(defun set-language (language)
  "Take every text from LANGUAGE's tables from now on. Editors already made
keep the labels they were made with, so clonsol does this once, as it starts."
  (destructuring-bind (messages descriptions code) (rest (assoc language *languages*))
    (declare (ignore code))
    (setf *messages* (symbol-value messages)
          *descriptions* (symbol-value descriptions)
          *language* language)))

(defun msg-in (language key &rest arguments)
  "The text for KEY in LANGUAGE, whatever language is in use."
  (let ((*messages* (symbol-value (second (assoc language *languages*)))))
    (apply #'msg key arguments)))
