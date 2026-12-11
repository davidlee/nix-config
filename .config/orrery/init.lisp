;;;; SLY:  (load "~/.config/orrery/init.lisp")

;; shutup with redefinition warnings
;; Only from SLY: as the session WM, orrery is already loaded, and reloading
;; it in a live session can stall river (orrery ISS-003).
(unless (find-package "ORRERY")
  (handler-bind ((sb-kernel:redefinition-warning #'muffle-warning))
    (asdf:load-system "orrery")))

(load "~/dev/orrery/src/commands/commands.lisp") ;; load default binds

(in-package #:orrery) ; eval in context

(defcommand toggle-share ()
  "The container the selection stands for: side by side, or stacked."
  (let ((*rules* '(share-h share-v)))
    (cycle-rule)))

;; A container already in another rule (master-stack, overlay, tabbed) goes to
;; share-h first, then toggles. Same for the root:
;;   (defcommand toggle-root-share () (let ((*rules* '(share-h share-v))) (cycle-root-rule)))

;; A scrolling strip of third-width columns at the root (orrery SL-020). Width
;; is a param of the strip's root, not a global default; it stays with the
;; root's run-h entry when the root's rule is cycled away and back.
(defcommand strip ()
  "Make the current cell's root a strip of columns a third of the screen wide."
  (set-rule 'run-h :root)
  (edit-tree (current-cell) (lambda (tree) (tree-set-param tree :root :width 1/3))))

;; Cycling a strip's column width (IMP-018's idea, where the width is one param).
;; run-h reads :width from the root's run-h entry and every column reads that
;; same number, so this steps one value rather than a weight per child.
(defparameter *strip-widths* '(1/5 1/4 1/3 1/2 2/3)
  "The widths STRIP-WIDTH-CYCLE steps a strip's columns through, as a share of
the cell, in order.")

(defun next-width (current widths)
  "The width after CURRENT in WIDTHS, the first after the last; the first when
CURRENT is not one of them."
  (or (second (member current widths)) (first widths)))

;; Through call-in-wm so it is safe from SLY as well as from a key: a tree write
;; belongs to the WM thread (orrery ADR-002).
(defcommand strip-width-cycle ()
  "Step the current cell's strip columns to the next width in *STRIP-WIDTHS*.
A root that is not a strip is left alone."
  (call-in-wm
   (lambda ()
     (let* ((cell (presented-cell))
            (root (tree-container-of (cell-tree cell) :root)))
       (when (and (container-p root) (eq 'run-h (container-rule root)))
         (let ((width (next-width (getf (rule-params root) :width 1/2)
                                  *strip-widths*)))
           (edit-tree cell
                      (lambda (tree) (tree-set-param tree :root :width width)))))))))

;;;; Accordion (orrery IDE-021, promoted by SL-024): the container's focused
;;;; child fills it while its siblings fold to strips — those before it above,
;;;; those after it below, so child order reads top to bottom (xmonad's
;;;; concertina, not i3's stacking). The rule is orrery's own now, ORRERY:ACCORDION,
;;;; with its traits and its strip chrome; the parameters are unchanged:
;;;;   :strip-height 28   how tall a strip is, in pixels
;;;;   :fold :hide       leave each strip's band empty instead of the window

;; Both go through call-in-wm so they are safe from SLY as well as from a key:
;; a rule write is a tree write, and the WM thread owns the tree (ADR-002).
(defcommand fold ()
  "Fold the container the selection stands for into a concertina. Cycle the
container's rule (Super+w) to leave it."
  (call-in-wm (lambda () (set-rule 'accordion))))

(defcommand fold-root ()
  "Fold the current cell's root into a concertina."
  (call-in-wm (lambda () (set-rule 'accordion :root))))

;;;; Float shadow, by eye (orrery IMP-119, SL-023 step 1), a prototype. The
;;;; style's :float-shadow is (offsets colour): one positive integer per layer,
;;;; its reach right and down alike, and one colour whose last byte is the
;;;; opacity, so layers darken where they overlap. SET-STYLE shows at once, so
;;;; from SLY:
;;;;   (float-shadow)                        ; the shipped look: 3 and 6 at 8%
;;;;   (float-shadow :opacity 0.3)           ; the same reach, darker
;;;;   (float-shadow :offsets '(4 10 20))    ; three layers
;;;;   (float-shadow :colour "#1a1a2e" :opacity 0.2)
;;;;   (float-shadow :offsets nil)           ; none
;;;;   (float-shadow :offset '(2 2))         ; thrown 2 px right and down
;;;; What it cannot do yet, because the style value has no room for it: a colour
;;;; per layer (SL-023's D2 — source work, not config). OFFSET reaches into the
;;;; model, orrery.model::*shadow-offset*, for the same reason: D3.

(defun float-shadow (&key (offsets '(3 6)) (opacity 0.08) (colour "#000000")
                       (offset '(2 2)))
  "Set the whole float shadow: one layer per element of OFFSETS, the pixels it
reaches right and down, each filled with COLOUR, an \"#rrggbb\" string, at
OPACITY, a real in [0, 1]. OFFSETS nil casts none. OFFSET, (x y), throws the
shadow that far right and down from the border box before its layers grow it,
so its ends stand in from the box's left and top edges; two non-negative
integers, kept in the model, not the style. Returns the new style."
  (unless (and (= 2 (length offset))
               (every (lambda (n) (and (integerp n) (<= 0 n))) offset))
    (error "float-shadow: OFFSET must be two non-negative integers: ~S" offset))
  (setf orrery.model::*shadow-offset* offset)
  (set-style :float-shadow
             (and offsets
                  (list offsets
                        (format nil "~a~2,'0x" colour
                                (round (* 255 (min 1 (max 0 opacity)))))))))

;;;; Style: chrome sizes, colours and fonts (orrery DEC-036). These are
;;;; orrery's shipped values (ORRERY.WM:DEFAULT-STYLE), written out so they can
;;;; be edited. SET-STYLE shows at once, so a one-off needs no reload:
;;;;   (set-style :selection-colour "#b8bb26")
;;;;   (set-style :rings (list (make-ring :width 2 :focused "#fe8019"
;;;;                                    :unfocused "#3c3836")))
;;;; Editing a value below and reloading this file makes it stick. Two things
;;;; live elsewhere: :float-shadow has its own helper just above, and a
;;;; container's :bar-height param (and accordion's :strip-height) beats
;;;; :bar-height here.

(set-style
 :inner-gap 20 :nested-gap 0              ; between neighbours, half per side;
                                        ;   nil: a nested container's children too
 :padding '(8 8 8 8)          ; a cell's inset before its tiles: top right
                                        ;   bottom left

 ;; :rings (list (make-ring :width 1 :reserved-p t
 ;;                         :focused "#282828" :unfocused "#282828")
 ;;              (make-ring :width 0 :reserved-p nil
 ;;                         :focused "#33442299"))

 :rings (list (make-ring :width 1 :reserved-p nil
                         :focused "#d5772099")
              (make-ring :width 1 :reserved-p nil
                         :focused "#d5772077")
              (make-ring :width 2 :reserved-p nil
                         :focused "#d5772055")
              (make-ring :width 2 :reserved-p nil
                         :focused "#d5772033"))

 :rings (list (make-ring :width 0))


 :inner-border '(:width 1 :focused "#555544" :unfocused "#343434")
 :outer-border '(:width 3 :reserved-p nil :focused "#282828" :unfocused "#282828")
 :container-border 1   ; leave out for none

 ;; ^ the border around each window, innermost first. FOCUSED is the focused
 ;;   window's colour, UNFOCUSED every other one's; with no ring width or no
 ;;   colour a band is skipped but still counted. An unreserved ring draws in
 ;;   the gap outside the window; :reserved-p t instead takes its width from
 ;;   the window, so its content shrinks. () for no border at all.
 :bar-height 22               ; a title or folded strip; 0 collapses it
 :title-bars t               ; t gives every visible tiled window a title

 :tab-focused '("#d58600" "#555544")   ; a shared tab bar: (fill text) for the
 :tab-active '("#303540" "#666666")    ;   focused tab, the container's active
 :tab-inactive '("#282828" "#555555")  ;   window, and every other one

 :bar-focused '("#d58600" "#ffffff")   ; a title or folded strip, same three
 :bar-active '("#303540" "#666666")    ;   cases as the tabs
 :bar-inactive '("#282828" "#999988")

 :bar-border "#555544"        ; the 1px line inside a bar, and the focused
                                        ;   window's inner border too, so it wants to
                                        ;   read on every face: one colour, not a pair
 :selection-width 3           ; the selection outline; 0 draws none
 :selection-colour "#00bbff"

 :font-family "ZedMono Nerd Font Mono Extd"
 :font-size 18

 :float-offset '(16 16)       ; where a new float lands, from its predecessor
 :float-margin 32)            ; how much of a clamped float stays on screen

;;;; Gaps, on one key. :inner-gap above is what a reload restores; this keeps it
;;;; aside while it is 0, so one press takes the gaps away and the next gives
;;;; them back as wide as they were, wherever SET-STYLE has since put them.
;;;; :nested-gap goes with it -- 0 to close, nil to open, which is the style's
;;;; own word for "as :inner-gap" and what the style block above says, so the
;;;; key and that setting cannot disagree. Both gaps move on the first press
;;;; after a reload, because the nested one is not 0 at rest.

(defparameter *saved-inner-gap* (style-inner-gap *style*)
  "The :inner-gap to put back when TOGGLE-GAPS opens the gaps again: what the
style block above sets, until the gap is taken away. A reload puts it back.")

(defcommand toggle-gaps ()
  "Close the gaps between windows, or open them again as wide as they were,
a nested container's children gapped with them."
  (let ((gap (style-inner-gap *style*)))
    (if (plusp gap)
        (progn (setf *saved-inner-gap* gap)
               (set-style :inner-gap 0 :nested-gap 0))
        (set-style :inner-gap *saved-inner-gap* :nested-gap nil))))

(bind "Super+Shift+g" 'toggle-gaps)

;;;; Per-context title bars (orrery IMP-116, a prototype for SL-026, decided
;;;; prototype-first and not designed). :title-bars above holds for every
;;;; window; this table overrides it per context, by name:
;;;;   ("browser" . nil)   titles off in that context, whatever is above
;;;;   ("code" . t)        titles on there, whatever is above
;;;; A context it does not name keeps the setting above, and so does a context
;;;; with no name and a cell that is no context's. To see the names:
;;;;   (mapcar #'context-name (context-sequence *wm*))
;;;; An entry is absolute, not relative: with :title-bars nil above, a lone
;;;; ("code" . t) gives titles only there. The table is read when a cell is
;;;; planned, so an edit takes effect at the next manage sequence: from SLY,
;;;; (push '("browser" . nil) *context-title-bars*) then (refresh); here, edit
;;;; below and reload. What it reaches: PLAN-INPUTS, an exported function,
;;;; redefined because a plan's style has no per-context form yet (DEC-036).
;;;; Nothing internal: the gap is a missing extension point, not an export.
;;;;
;;;; Three layers, each beating the one before it: the pin the session key set
;;;; (*CONTEXT-TITLE-BAR-PINS*, by context, named or not, and forgotten on a
;;;; reload), the names in *CONTEXT-TITLE-BARS*, and :title-bars above.
;;;;   Super+Ctrl+b   pin the current context to the opposite of what it shows
;;;;   Super+Shift+b  flip the setting above, which every unpinned, unnamed
;;;;                  context follows

(defparameter *context-title-bars*
  '()  ; such as (("browser" . nil) ("code" . t))
  "Per-context :title-bars, (NAME . on-or-off), for the contexts a key has not
pinned. A context not named here keeps *STYLE*'s setting; a value other than T
or NIL counts as on.")

(defparameter *context-title-bar-pins*
  '()
  "What TOGGLE-CONTEXT-TITLE-BARS has pinned this session, (CONTEXT . on-or-off)
in the order pinned: it beats both the names above and *STYLE*'s setting, and a
reload of this file forgets it.")

(defvar *title-bar-styles* nil
  "The styles derived from *STYLE* for the two title-bar settings: (source, on,
off). Plans and drags compare styles with EQ, so each of the two must be one
object for as long as the *STYLE* it came from.")

;; The unwrapped PLAN-INPUTS, taken once: a reload wraps this again, not the
;; last wrapper.
(unless (fboundp 'bare-plan-inputs)
  (setf (symbol-function 'bare-plan-inputs) (symbol-function 'plan-inputs)))

(defun context-titles-p (wm cell)
  "Whether CELL's context has titles: its pin in *CONTEXT-TITLE-BAR-PINS*, else
its entry in *CONTEXT-TITLE-BARS*, else *STYLE*'s :title-bars."
  (let* ((context (cell-context wm cell))
         (name (and context (context-name context)))
         (pin (assoc context *context-title-bar-pins* :test #'eq))
         (entry (and name (assoc name *context-title-bars* :test #'equal))))
    (cond (pin (not (null (cdr pin))))
          (entry (not (null (cdr entry))))
          (t (style-title-bars *style*)))))

(defun title-bar-styles ()
  "The two styles of *STYLE*'s chrome that differ only in :title-bars, as
(source on off), made once per *STYLE*."
  (unless (eq (first *title-bar-styles*) *style*)
    (setf *title-bar-styles*
          (list *style*
                (style-with *style* :title-bars t)
                (style-with *style* :title-bars nil))))
  *title-bar-styles*)

(defun context-style (wm cell)
  "The style a plan of CELL reads: *STYLE* itself when CELL's context asks for
what *STYLE* gives, else *STYLE* with the other :title-bars -- the same object
on every call until *STYLE* changes, so a plan stays current and a drag is not
ended by a style it has not seen."
  (let ((on-p (context-titles-p wm cell)))
    (if (eq on-p (style-title-bars *style*))
        *style*
        (let ((variants (title-bar-styles)))
          (if on-p (second variants) (third variants))))))

(defun plan-inputs (wm &optional (cell (presented-cell wm)))
  "What a plan of CELL is evaluated from -- PLAN-INPUTS, with the style narrowed
to the one CELL's context asks for."
  (multiple-value-bind (area history style camera) (bare-plan-inputs wm cell)
    (declare (ignore style))
    (values area history (context-style wm cell) camera)))

;;;; Two keys, and neither needs a (refresh): a command runs in a manage
;;;; sequence before that sequence arranges, and SET-STYLE says it arranges in
;;;; the sequence carrying it.
;;;; The binds sit here, not with the others below, so this prototype lifts out
;;;; whole.

(defcommand toggle-title-bars ()
  "Give every window a title, or take them all away. A context pinned or named
keeps its own setting, because that is what a pin is for, and SET-STYLE's new
default is what the rest follow; a reload of this file puts the default back."
  (set-style :title-bars (not (style-title-bars *style*))))

(defun pin-context-titles (wm cell)
  "Pin titles in CELL's context the other way round from what it shows now, and
answer the setting pinned. A second pin changes the one already there, so the
key flips whatever a pin, a name or the setting above gave."
  (let* ((context (cell-context wm cell))
         (on-p (not (context-titles-p wm cell)))
         (pin (assoc context *context-title-bar-pins* :test #'eq)))
    (if pin
        (setf (cdr pin) on-p)
        (setf *context-title-bar-pins*
              (cons (cons context on-p) *context-title-bar-pins*)))
    on-p))

(defcommand toggle-context-title-bars ()
  "Pin titles the other way round in the current context, ahead of the table and
the setting above. Memory only: a reload of this file forgets the pin."
  (call-in-wm (lambda () (pin-context-titles *wm* (presented-cell *wm*)))))

(bind "Super+Shift+b" 'toggle-title-bars)
(bind "Super+Ctrl+b" 'toggle-context-title-bars)

;;;; Personal keys, ported from ~/.config/umbriel/keybinds. The default keymap
;;;; already has the media, brightness, lock, display power and screenshot
;;;; keys (orrery IMP-070).

(define-shell-commands
  (start-ghostty "ghostty" "Start a terminal, ghostty.")
  (start-kitty "kitty" "Start a terminal, kitty.")
  (start-firefox "firefox" "Start a browser, firefox.")
  (toggle-vicinae "vicinae toggle" "Show vicinae's launcher, or hide it.")
  (toggle-launcher "noctalia msg panel-toggle launcher" "Toggle noctalia's launcher.")
  (toggle-clipboard "noctalia msg panel-toggle clipboard" "Toggle noctalia's clipboard history.")
  (open-session-panel "noctalia msg panel-open session" "Open noctalia's session panel.")
  (toggle-settings "noctalia msg settings-toggle" "Toggle noctalia's settings.")
  (toggle-wallpaper "noctalia msg panel-toggle wallpaper" "Toggle noctalia's wallpaper panel.")
  (toggle-control-center "noctalia msg panel-toggle control-center" "Toggle noctalia's control centre.")
  (toggle-notifications "noctalia msg panel-toggle control-center notifications"
                        "Toggle noctalia's notifications.")
  (toggle-dnd "noctalia msg notification-dnd-toggle" "Toggle do-not-disturb.")
  (reset-mic-volume "noctalia msg mic-volume-set 100" "Set the microphone volume to 100%.")
  (toggle-audio-sink "~/.config/umbriel/scripts/toggle-audio-sink"
                     "Switch the default sink between speakers and headphones.")
  (toggle-dictation "~/.local/bin/dictate toggle" "Start or stop streaming dictation.")
  (annotate-area "~/.config/umbriel/scripts/screenshot area"
                 "Capture a region and annotate it in satty.")
  (annotate-screen "~/.config/umbriel/scripts/screenshot screen"
                   "Capture the screen and annotate it in satty.")
  (show-clock "ghostty --title=CLOCK -e clock-rs --fmt \"%d %b\" -c \"#ff7700\""
              "Open a clock window.")
  (toggle-quick-terminal "ghostty +toggle-quick-terminal"
                         "Toggle ghostty's quick terminal.")
  (rescue-terminal "systemd-run --user --scope --slice=session.slice --quiet kitty --class emergency-htop -o initial_window_width=120c -o initial_window_height=40c -e htop"
                   "htop in session.slice, which oom.nix protects from app.slice hogs.")
  ;; Pickers over orrery's control socket (orrery SL-011).
  (pick-context "orrery contexts | noctalia dmenu | orrery switch-context -"
                "Pick a context in noctalia and switch to it.")
  (pick-window "orrery windows | noctalia dmenu | orrery attach-window -"
               "Pick a window in noctalia and attach it to the current context."))

(bind "Ctrl+Alt+Delete" 'open-session-panel)
(bind "Ctrl+Shift+grave" 'toggle-quick-terminal)

(bind "Super+Ctrl+Delete" 'rescue-terminal)
(bind "Super+Return" 'start-ghostty)
(bind "Super+Shift+Return" 'start-firefox)
(bind "Super+space" 'toggle-vicinae)
(bind "Super+Alt+space" 'toggle-launcher)

(bind "Super+Ctrl+comma" 'toggle-settings)
(bind "Super+Home" 'focus-previous)
(bind "Super+End" 'focus-next)
(bind "Super+Shift+u" 'toggle-dnd)
(bind "Super+Ctrl+m" 'reset-mic-volume)
(bind "Super+backslash" 'toggle-audio-sink)
(bind "F9" 'toggle-dictation)
(bind "F10" 'annotate-area)
(bind "Ctrl+F10" 'annotate-screen)

(bind "Ctrl+Alt+Shift+l" 'show-clock)
(bind "Super+l" 'toggle-control-center)
(bind "Super+Shift+j" 'pick-window)
(bind "Super+j" 'pick-context)
(bind "Super+y" 'toggle-wallpaper)
(bind "Super+u" 'toggle-notifications)

(bind "Super+Ctrl+Shift+r" 'stop) ;; restart intact from .worktrees/stable
(bind "Super+t" 'toggle-share)
(bind "Super+Shift+s" 'strip)
(bind "Super+Shift+w" 'strip-width-cycle)
(bind "Super+Shift+e" 'exit-session)
(bind "Super+p" 'shape-mode)

(bind "Super+q" 'close-window)
(bind "Super+k" 'start-kitty)
(bind "Super+c" 'toggle-clipboard)

;; Contexts by number, as workspaces: Super+N switches, Super+Shift+N
;; moves the focused window there (you stay). Lambdas until orrery IMP-019
;; gives bindings arguments. FOCUSED-WINDOW is internal: MOVE-WINDOW takes the
;; window before the destination, so a destination alone cannot be passed.
(loop for n from 1 to 9
      do (let ((n n))
           (bind (format nil "Super+~D" n) (lambda () (switch-context n)))
           (bind (format nil "Super+Shift+~D" n)
                 (lambda () (move-window (orrery.commands::focused-window) n)))))

;; Raise or run, as umbriel's apps.toml: cycle an app's windows in a stable
;; order, or start it. Lambdas until orrery IMP-019.
(loop for (key app-id command)
        in '(("Ctrl+Alt+Shift+grave" "emacs" "emacsclient -n -c")
             ("Super+apostrophe" "com.mitchellh.ghostty" "ghostty")
             ("Ctrl+Alt+Shift+b" "firefox-devedition" "firefox")
             ("Super+semicolon" "kitty" "kitty")
             ("Ctrl+Alt+Shift+e" "org.kde.dolphin" "dolphin")
             ("Super+Ctrl+Alt+Shift+e" "dev.noctalia.luciole" "luciole")
             ("Super+e" "io.github.lgse.Strata" "strata")

             ("Ctrl+Alt+Shift+g" "signal" "signal")
             ("Ctrl+Alt+Shift+y" "spotify" "spotify")
             ("Ctrl+Alt+Shift+1" "1password" "com.1password.OnePassword")
             ("Ctrl+Alt+Shift+c" "fastmail" "com-fastmail-fastmail")
                                        ;("Ctrl+Alt+Shift+d" "discord")
                                        ;("Ctrl+Alt+Shift+c" "edit")
             )
      do (let ((app-id app-id) (command command))
           (bind key (lambda () (raise-or-run app-id command)))))

;;;; The tail of MOVE: what to do when a move stops (orrery RFC-004 T9, a
;;;; prototype). MOVE returns nil when something moved, else why not
;;;; (orrery ISS-029): (:no-subject), (:no-candidate), or (:inadmissible
;;;; CONSTRAINT RULE) with CONSTRAINT :no-axis, :along-axis or :root-only.
;;;; To try another tail, (setf *move-tail* (lambda (stop side) ...)) from SLY
;;;; and press the key again; reloading this file puts this one back.
;;;; Needs the running image to have the TREE-MOVE that returns a stop: until
;;;; then MOVE returns nil and the tail never runs.
;;;; Gaps this marks: no cell "on the output to the right", so the next context
;;;; stands in for it; no exported way to send a window to the front of its row.

;; WRAP-ROOT-ANYWAY does what orrery's WRAP-ROOT refuses for a root with no
;; axis (orrery DEC-175): the window leaves the tree and sits beside all of it
;; in a new root, share-h for :left and :right, share-v for :top and :bottom.
;; Internal reaches, each a gap: no exported wrap that takes an override, and
;; no exported edit of the focused window's tree.
(defun wrap-root-anyway (tree window side)
  "TREE with WINDOW taken out and placed beside the whole of it on SIDE."
  (let ((child (orrery.model::tree-child tree window)))
    (orrery.model::normalise
     (orrery.model::container
      (orrery.model::side-rule side)
      :children (orrery.model::side-ordered
                 side
                 (orrery.model::fresh-child child)
                 (orrery.model::child
                  (orrery.model::tree-remove-windows tree (list window))))))))

(defparameter *move-tail*
  (lambda (stop side)
    ;; A master-stack (or tabbed, or overlay) root stops a move outwards with
    ;; :no-axis: wrap it, so the window is pushed out beside the layout.
    (when (eq (second stop) :no-axis)
      (orrery.commands::edit-focused-window #'wrap-root-anyway side)))
  "Called with MOVE's stop and the side when a move did nothing.")

(defun move-then-tail (side)
  "Move the selected item towards SIDE; when nothing moved, run *MOVE-TAIL*."
  (let ((stop (move side)))
    (when stop
      (funcall *move-tail* stop side))))

;; Lambdas until orrery IMP-019.
(loop for (key side) in '(("Super+Shift+Left" :left) ("Super+Shift+Right" :right)
                          ("Super+Shift+Up" :top) ("Super+Shift+Down" :bottom))
      do (let ((side side))
           (bind key (lambda () (move-then-tail side)))))

;;;; A window that enters a master-stack from above or below becomes the
;;;; master (orrery IMP-120, a prototype). Orrery's own entry puts it last, at
;;;; the bottom of the stack; from the left or right it is unchanged. One
;;;; internal reach: MASTER-STACK-ENTRY, to keep the sideways answers.
;;;; To go back: (setf (rule-traits 'master-stack) *master-stack-traits*).

(defun master-stack-entry-as-master (container side &rest inputs)
  "Master-stack's entry, but a window travelling :top or :bottom becomes the
master."
  (if (member side '(:top :bottom))
      :first
      (apply 'orrery.model::master-stack-entry container side inputs)))

(defvar *master-stack-traits* (rule-traits 'master-stack)
  "Master-stack's traits as orrery shipped them.")

(let ((traits *master-stack-traits*))
  (setf (rule-traits 'master-stack)
        (make-rule-traits :axis (rule-traits-axis traits)
                          :transparent-p (rule-traits-transparent-p traits)
                          :move-edge (rule-traits-move-edge traits)
                          :step (rule-traits-step traits)
                          :beside (rule-traits-beside traits)
                          :entry 'master-stack-entry-as-master
                          :mirror (rule-traits-mirror traits)
                          :reserve (rule-traits-reserve traits))))

;;;; Introspection, from SLY: (show-tree) for the current context, (show-tree 5)
;;;; for the fifth. Rule, params and weight per container; app id, title and
;;;; id per window; * marks the focused window. Read-only; runs on the WM
;;;; thread through CALL-IN-WM, so it is safe off it.

(defun tree-lines (item &optional (depth 0) (weight 1))
  "Indented lines for ITEM, a container or a window, DEPTH deep."
  (let ((pad (make-string (* 2 depth) :initial-element #\Space))
        (w (if (= weight 1) "" (format nil "  ×~a" weight))))
    (if (orrery.model::container-p item)
        (cons (format nil "~a~(~a~)~@[ ~s~]~a" pad (orrery.model::container-rule item)
                      (orrery.model::rule-params item) w)
              (loop for child in (orrery.model::container-children item)
                    append (tree-lines (orrery.model::child-item child) (1+ depth)
                                       (orrery.model::child-weight child))))
        (list (format nil "~a~:[ ~;*~]~a  ~s  ~a~a" pad
                      (eq item (orrery.commands::focused-window))
                      (window-app-id item) (window-title item) (window-id item) w)))))

(defun show-tree (&optional position)
  "Print the tree of the context at 1-based POSITION, the current one by default."
  (format t "~{~a~%~}"
          (call-in-wm
           (lambda ()
             (let* ((context (if position
                                 (nth (1- position) (context-sequence *wm*))
                                 (current-context)))
                    (cell (context-cell context)))
               (list* (format nil "context ~a  camera ~a  floats ~a"
                              (context-id context)
                              (orrery.model::camera-x (cell-camera cell))
                              (length (cell-floating cell)))
                      (tree-lines (cell-tree cell)))))))
  (values))

(defparameter *services*
  '("noctalia"
    "vicinae server"
    "1password --silent"
    "signal-desktop"))

;; Start orrery and its services only if orrery isn't running yet.
(unless orrery:*wm*
  (orrery:start :display "wayland-1")   ; the name `just nested` printed
  (mapc #'orrery:spawn *services*))

;;;; slynk, when run as the session WM (scripts/session.lisp → orrery:main).
;;;; Loaded from SLY instead, slynk is already here and this does nothing.
;;;; $XDG_DATA_HOME/sly links to the SLY your Emacs loads (Home Manager,
;;;; flakes features/editor/emacs.nix), so this slynk matches it across updates.
(unless (find-package "SLYNK")
  (asdf:load-asd (uiop:xdg-data-home "sly/slynk/slynk.asd"))
  (asdf:load-system "slynk")
  (uiop:symbol-call '#:slynk '#:create-server :port 4008 :dont-close t))
