(defpackage #:clonsol
  (:use #:cl)
  (:export #:main
           #:version
           ;; Graphics (design.md, "Runtime API")
           #:cls #:pset #:pget #:line #:rect #:rectfill #:circ #:circfill
           #:color #:camera #:clip #:pal #:palt
           ;; Text
           #:text #:text-width
           ;; Sprites and map
           #:spr #:sspr #:sget #:sset #:fget #:fset #:mget #:mset #:tilemap
           ;; Input
           #:btn #:btnp #:mouse-x #:mouse-y #:mouse-button #:mouse-buttonp
           ;; Sound
           #:sfx #:sfx-stop #:music #:music-stop
           #:sound #:defsfx #:song #:defsong #:transpose #:repeat-notes #:sfx-code
           ;; Time
           #:frame-count #:seconds
           ;; Errors
           #:retry #:skip-frame #:*errors-to-sly*
           ;; Console commands
           #:new-cart #:load-cart #:save-cart #:run-cart #:stop-cart #:reload-cart
           #:reset-cart #:list-carts #:export-cart #:import-cart #:export-web #:help #:watch #:unwatch
           #:restore-autosave #:list-backups #:restore-cart #:delete-cart #:rename-cart
           ;; The editors in a phone's browser (item 093)
           #:web-start #:web-stop
           #:use-language))


;;; Clonsol's own code, in layers (design.md, "Packages"; backlog item 111).
;;; Each uses the ones before it and exports what later layers use; a
;;; helper a layer keeps to itself cannot be redefined by a later one by
;;; mistake. CLONSOL itself exports only the API that carts use; after
;;; loading, internal-names.lisp makes every internal name readable as
;;; CLONSOL::NAME too, for Slynk, the tests and the browser's boot file.

(defpackage #:clonsol.runtime
  (:use #:cl #:clonsol)
  (:export #:*game-deaf*
           #:part-events #:tied-on-p #:map-parts #:part-cells #:put-in-bar #:normal-score #:cells-bar #:new-part #:*new-parts* #:empty-bar #:pitch-in-range-p #:make-note #:*letter-semitones* #:spelled-pitch #:separator-line #:*argb-palette* #:*audio-block* #:*audio-send* #:*audio-state* #:*cart* #:*cart-frames*
           #:*cart-package* #:*code-patterns* #:*code-sfx* #:*console* #:*dynamics* #:*frame-rate*
           #:*in-critical-section* #:*input* #:*inspector* #:*instruments* #:*last-error*
           #:*loop-state* #:*main-thread* #:*messages* #:*default-language* #:*language* #:*mode* #:*note-names* #:*pattern-bank* #:*score-songs*
           #:*screen* #:*sfx-bank* #:*sheet* #:*sprite-flags* #:*stop-requested* #:*tab*
           #:*tempo-range* #:*tile-map* #:*time-signatures* #:*version* #:*watches* #:*web*
           #:+channels+ #:+map-height+ #:+map-width+ #:+pattern-count+ #:+pitches+ #:+players+
           #:+sample-rate+ #:+screen-height+ #:+screen-pixels+ #:+screen-width+ #:+sfx-notes+
           #:+sheet-size+ #:+steps-per-whole+ #:+ticks-per-second+ #:a #:apply-audio-command
           #:audio-command #:audio-mixer #:audio-paused #:bar-cells
           #:bar-pattern #:bars #:bars-per-pattern #:buffer #:button #:c #:call-callback #:cart
           #:cart-autosaved #:cart-code #:cart-code-writer #:cart-loaded-code #:cart-directory #:cart-dirty #:cart-error #:cart-flags
           #:cart-fps #:cart-last-autosave #:cart-metadata #:cart-music #:cart-name #:cart-open-p
           #:cart-package #:cart-package-name #:cart-saved #:cart-scores #:cart-sfx #:cart-sheet #:cart-stored-code
           #:cart-tile-map #:change-bar #:change-part #:chord-p #:clamp #:code-files #:color-rgb
           #:compile-scores #:condition-text #:copy-cart-data-to-runtime #:critical-section
           #:data-id #:digit-key #:do-circle-octant #:down #:drain-work-queue #:end
           #:ensure-cart-package #:event-at #:event-starts #:event-tied-p #:file-text #:flip
           #:forget-code-music #:game-package #:glyph #:in-window-x #:in-window-y #:input
           #:input-key-down #:input-key-up #:input-mouse-button #:input-mouse-motion
           #:input-mouse-wheel #:input-pad-button #:input-release-all #:input-release-pad
           #:input-text #:k #:key-event-key #:key-event-modifiers #:key-event-repeat
           #:key-event-text #:key-held-p #:loops-p #:make-cart
           #:make-input #:make-key-event #:make-pattern #:make-sfx #:map-hex-rows
           #:mouse-wheel #:mouse-wheel-x #:msg #:music-ended-p
           #:music-holds-channel-p #:muted #:new-score #:symbol-description #:language-code #:language-named #:msg-in #:set-language #:start-language
           #:note #:note-cart-change #:note-parts #:note-pitch
           #:note-step #:now #:owned-ids #:parse-bundle #:part-bars #:part-clef
           #:part-instrument #:part-volume #:pattern #:pattern-empty-p #:pattern-flags
           #:pattern-from-data #:pattern-id #:pattern-slots #:pattern-to-data #:pause-audio #:place
           #:plain-code-text #:pointer-kind #:read-cart-files
           #:read-data-string #:render-safely #:reset-draw-state #:rest-p #:rest-symbol
           #:resume-audio #:rgb-components #:score-bar #:score-bar-count #:score-full #:score-key
           #:score-loop #:score-name #:score-parts #:score-songs #:score-steps
           #:score-tempo #:score-time #:screen->argb #:call-in-main-thread
           #:send-to-main-thread #:set-frame-rate
           #:set-game-view #:setting #:change-setting
           #:write-unwritten-settings #:sfx-from-data #:sfx-id
           #:sfx-loop-end #:sfx-loop-start #:sfx-name #:sfx-note-effect #:sfx-note-pitch
           #:sfx-empty-p #:sfx-note-volume #:sfx-note-waveform #:sfx-notes
           #:sfx-speed #:sfx-to-data #:sheet #:sheet-hex-rows #:size
           #:sorted-rect #:split-at #:sprite-origin #:step-input #:step-spec
           #:stop-at-safe-point #:stop-game-sounds #:take-escape #:take-key-events #:take-text
           #:tempo-speed #:text-lines #:tile-map #:truncate-text #:untabify #:view-x
           #:view-y #:wheel #:with-key #:with-tie #:word-breaks #:wrap-words
           #:write-file-atomically #:written-lengths #:fsync-path #:rename-path #:win32-errno
           ;; Where the sound is, for the editors (item 164)
           #:playing-pattern #:playing-position
           ;; For the page that plays a cart (web/page.lisp, item 203)
           #:framebuffer #:player-error #:player-frame #:player-key #:player-load #:player-pad)
  (:documentation "The game runtime, which the browser's player loads alone: drawing, font, input, sprites, sound, music, carts as data, the player (src/package.lisp to src/player.lisp)."))

(defpackage #:clonsol.console
  (:use #:cl #:clonsol #:clonsol.runtime)
  (:export #:*game-beside* #:console-event #:game-fills-window-p #:insert-text #:scroll-console
           #:*after-save-functions* #:*audio-local* #:*audio-tap* #:*cart-policy*
           #:*console-definitions* #:*enter-seat-hook* #:*finish-parts*
           #:*frame-parts* #:*frame-stats* #:*nested-loop* #:*panel* #:*panel-locals* #:*panel-loop-function*
           #:*platform* #:*redraw-count* #:*seat* #:*slynk-port* #:*ui* #:*unavailable-value*
           #:beat #:call-frame-again #:call-noting-compiler #:canvas #:cart-directory-path #:cart-home
           #:cart-name< #:cart-names #:carts-directory #:examples-directory #:clear-window #:clipboard-text
           #:close-platform #:close-ui #:common-prefix #:completion-list #:completions
           #:condition-explanation #:console #:console-io #:console-package #:console-waiting-p #:cursor
           #:draw-canvas-region #:draw-checker #:draw-faded-canvas-region #:draw-console #:draw-game-screen #:draw-inspector #:draw-watches
           #:failure-reason #:fallback-restart #:first-start-p #:frame-finish #:frame-info-args
           #:frame-info-call #:frame-info-file #:frame-info-line #:frame-info-locals #:frame-info-name #:frame-period
           #:frame-restart-problem #:frame-start #:function-name-symbol #:game-of-open-cart-p
           #:handle-console-keys #:hidden-frame-count #:hover #:hover-shown #:hover-since #:hover-widget #:inspect-value
           #:install-example-carts #:item-index #:key-keyword #:lisp-runs #:nested-frames #:make-console
           #:make-frame-stats #:make-greeting-console #:make-hover #:make-pending-press #:make-seat
           #:clamp-font-size #:font-cell-size #:font-cell-width #:make-memory-ui #:mark #:maybe-autosave #:maybe-check-unsaved
           #:mouse-state-button #:mouse-state-down #:mouse-state-x #:mouse-state-y #:newline #:notice #:number-token-p
           #:open-platform #:open-window-ui #:operator-before #:own-restart-p #:panel #:panel-choice
           #:panel-all-frames #:panel-condition #:panel-expanded #:panel-focus #:panel-frames #:panel-item
           #:panel-bottom #:panel-items #:panel-level #:panel-mouse-was-down #:panel-note #:panel-own-restart-count
           #:panel-pointer-down #:panel-press-below
           #:panel-restart-count
           #:panel-restarts #:panel-rows #:panel-selected #:panel-target-frame #:pending-press-time
           #:pending-press-tooltip #:pending-press-x #:pending-press-y #:pixel
           #:platform-audio-rate #:platform-info #:poll-events #:present-game #:present-window
           #:queue-audio #:queued-audio-samples #:read-ui-pixels #:request-redraw
           #:run-cart-callbacks #:run-frames #:run-open-cart #:runs-slice #:safe-autosave
           #:console-lines-since #:console-mark #:word-wrap-runs
           #:say-compiler-notes #:scan-lisp #:seat #:seat-games #:seat-hidden #:seat-hover #:seat-input #:seat-mouse
           #:seat-notice #:seat-notice-since #:seat-notice-sticky #:seat-pending
           #:seat-bar-columns #:seat-status-top #:seat-touch-row #:seat-stop-rect #:seat-tab-rects #:report-internal-error #:seat-ui #:seat-watch-rows #:selected-frame #:set-clipboard-text
           #:set-ui-font-size #:set-window-title #:show #:show-system-cursor #:shown-flags #:shown-frame-indices #:shown-locals
           #:shown-sheet #:shown-tile-map #:split-atoms #:start-audio #:start-slynk
           #:start-watchdog #:stop-audio #:stop-game #:stop-slynk #:stop-watchdog
           #:struct-redefinition #:symbol-chars-p #:symbol-hint #:take-disk-changes #:ui
           #:ui-canvas #:ui-cell-width #:ui-clear #:ui-columns #:ui-dirty #:ui-fill-rect #:ui-font-path
           #:ui-height #:ui-line #:ui-line-height #:ui-rect #:ui-rows #:ui-size #:ui-text
           #:ui-faint-line #:ui-label #:label-pixels #:fit-label #:ui-round-rect #:ui-smooth-line #:ui-ellipse #:mixed-color #:corner-radius #:ui-shapes #:ui-text-runs #:ui-width #:*see-through-palette* #:*color-palette* #:canvas-kept #:update-canvas-region #:update-canvas #:update-watches #:user-frame-p #:user-package #:valid-cart-name-p
           #:wait-for-frame #:watch-click #:watch-strip-height #:widget #:with-cart-output
           #:with-console-io #:with-debugger #:with-eval-restarts #:with-seat #:with-ui-clip
           ;; For the list of games (item 168)
           #:autosave-newer-p
           ;; The cart's code files, for the code editor (item 169)
           #:code-file-name #:code-file-problem #:insert-code-file #:move-code-file
           #:new-code-file-text #:remove-code-file #:rename-code-file)
  (:documentation "The console around the runtime: window and UI layer, seats, the scrollback and streams, errors and the restart panel's model, the watchdog, the frame loop, carts on disk, the REPL, the inspector and the book's tools."))

(defpackage #:clonsol.shell
  (:use #:cl #:clonsol #:clonsol.runtime #:clonsol.console)
  (:export #:*editors* #:*gesture* #:*narrowest-columns* #:*pointer-button* #:editor-buttons #:editor-cart-opened #:editor-sideways-wheel #:bump-number #:button-action
           #:button-chosen #:button-color #:button-label #:button-pressed #:heading #:heading-label #:make-heading #:choose-button #:heading-cells #:amend-last-change #:connect-key-buttons #:draw-editor #:draw-frame #:draw-label
           #:draw-hover-tooltip #:draw-mouse-cursor #:draw-shell #:draw-tab #:draw-tooltip #:draw-widget #:editor #:editor-cancel #:editor-drag
           #:editor-help #:editor-hover #:editor-status #:editor-status-sizing #:editor-update #:editor-key #:editor-press #:editor-release #:editor-text
           #:editor-undo #:editor-wheel #:editor-widgets #:expire-notice #:field-cancel #:field-text #:field-typable-p #:font-size-step #:handle-shell-input
           #:inside-p #:key-button #:key-button-active #:key-button-active-p #:key-button-cells #:key-button-key
           #:layout-editor #:layout-tab #:make-button #:make-key-button #:make-number-field #:mouse-taken-elsewhere
           #:make-palette-picker #:make-sprite-picker #:make-toggle #:make-undo-stack #:notify
           #:number-field #:number-field-label #:number-field-maximum #:number-field-on-change
           #:number-field-value #:palette-picker-on-change #:palette-picker-selected #:perform
           #:pick-colour #:redo #:register-editor #:run-key #:save-key #:shell-escape #:shift-held-p #:shell-keys #:shell-mouse #:show-notice #:show-tab
           #:sprite-picker-on-change #:sprite-picker-selected #:status-lines
           #:picker-bar-width #:picker-sprite-at #:scroll-picker #:set-picker-span #:same-cells-p #:sheet-canvas #:show-sprite
           #:picker-height-for #:picker-rows #:sprite-picker-rectangle #:sprite-picker-scroll #:sprite-picker-span-height
           #:sprite-picker-span-width
           #:status-width #:bar-hit #:tab-bar-height #:tab-editor #:tab-for-key #:toggle #:toggle-label
           #:toggle-on-change #:toggle-value #:make-scroller #:scroller-on-change #:scroller-position
           #:scroller-shown #:scroller-total #:bar-thumb #:undo #:finish-held #:held-before #:held-restore #:hold-changes #:perform-changes #:reset-undo
           #:row-height #:pixel-scale #:place-in-columns #:widget-drag #:widget-height
           #:widget-press #:widget-release #:widget-tooltip #:widget-width #:widget-x #:widget-y
           #:window-title
           ;; Content areas: the editors' own parts as widgets (item 161)
           #:content-area #:content-area-editor #:editor-areas #:editor-overlay #:widget-buttons
           #:widget-hover #:widget-rect #:widget-sideways-wheel #:widget-wheel #:sprite-picker-hover
           ;; Editing a grid of cells: the sprite and map editors (item 163)
           #:copy-selection #:corners-selection #:make-selection #:selection-height #:selection-inside-p
           #:selection-width #:selection-x #:selection-y
           #:edited-arrays #:grid-change #:grid-clear #:grid-copy #:grid-fill #:grid-inside-p #:grid-line
           #:grid-on-p #:grid-paste #:grid-put #:grid-ref #:grid-restore #:grid-keeper #:hold-grid-changes #:make-grid
           #:map-line-points #:make-tool-buttons #:place-strip #:place-sheet #:smallest-sheet-width #:show-tool #:tool-key #:tool-message
           #:editor-stroke #:finish-stroke #:grid-editor #:grid-view #:make-stroke #:stroke-drag #:stroke-end #:stroke-held
           #:stroke-last-x #:stroke-last-y #:stroke-mode #:stroke-x0 #:stroke-y0
           ;; Pictures of sound effects and their overview (item 141)
           #:*wave-colours* #:draw-bar #:draw-preview-bars #:make-sfx-overview #:sfx-overview
           #:sfx-overview-on-choose #:sfx-overview-selected #:wave-colour #:widget-key #:draw-wave #:draw-notes
           ;; The list of the sound effects there are
           #:make-sound-list #:sound-list-selected #:sound-list-on-choose #:sound-list-on-drop #:sound-list-carried
           #:follow-selected-sound #:first-free-sound #:draw-carried-sound #:sound-title #:sound-at
           #:place-row #:row-cells #:make-key-button #:button-chosen-p #:button-pressed #:button-chosen
           ;; Widgets bound to their editor, key buttons, rows and the piano (item 164)
           #:bind-widget #:bound-value #:button-text #:field-value #:toggle-on-p
           #:make-key-buttons #:mark-active #:with-cells #:key-button-group #:place-groups
           #:make-piano #:piano-octave #:piano-marked #:piano-on-press #:piano-on-pass #:piano-white-count #:piano-offset
           ;; Panels, icons and icon buttons
           #:add-panel #:button-icon #:draw-button-ground #:draw-centred-label #:+sheet-sprites+ #:picker-cell-for #:draw-icon #:draw-panels #:editor-gap #:editor-panels #:forget-panels
           #:icon-button-size #:palette-picker-columns #:place-icons #:widget-hot-p
           ;; A menu of choices over an editor (item 169)
           #:make-menu #:menu #:menu-items #:menu-on-close #:menu-selected #:menu-title #:open-menu)
  (:documentation "Shared widgets, the undo model and the editor shell with its tabs."))

(defpackage #:clonsol.editors
  (:use #:cl #:clonsol #:clonsol.runtime #:clonsol.console #:clonsol.shell)
  (:export #:run-beside-frame #:shown-beside
           #:buffer-file #:code-buffers #:current-index #:definition-line #:edit #:insert-string
           #:line-count #:line-length #:move #:set-cursor #:show-definition #:show-source #:sync-with-cart)
  (:documentation "The editors: sprites, map, code, sound effects, music, sheet music."))

(defpackage #:clonsol.app
  (:use #:cl #:clonsol #:clonsol.runtime #:clonsol.console #:clonsol.shell #:clonsol.editors)
  (:documentation "What is built on everything: the restart panel, ED, the editors in a browser, the console's screens and keys, startup."))

(defpackage #:clonsol-toolkit
  (:use #:cl)
  (:export #:sdraw #:sdraw-loop #:scrawl #:dtrace #:duntrace #:ppmx #:return-from-frame #:restart-frame #:*inspected* #:gc)
  (:documentation "The book's tools: SDRAW, DTRACE, PPMX (backlog item 028)."))

(defpackage #:clonsol-user
  (:use #:cl #:clonsol #:clonsol-toolkit)
  (:documentation "The console's package when no cart is open."))
