# drap

![the opening](screenshots/opening.png)

A sheet hangs from a line. You shake it, the wind takes it, a peg comes off:
its folds are the waveform. This is scanned synthesis: an object moves slowly,
at the speed of a hand, and its shape is read round and round at the speed of
a note. How fast it is read is the pitch. The cloth is the timbre, so the
timbre moves as cloth does. A whole chord reads the same sheet: one gesture
goes through all of it. A sheet at rest is silent.

What the screen draws, what the lights of a grid show and what you hear are
the same 128 numbers.

## Install

- **distaff**: open the scripts store (the bag button, top right), find it on
  the *made for distaff* shelf, press **get**, then **restart** when the page
  asks.
- **norns**: in maiden, `;install https://github.com/pinktentacle/drap`, then
  SYSTEM > RESTART once so its engine is loaded. It needs no other plugin.

## Play

It plays by itself: a slow chord, and the wind. Then:

| | |
|---|---|
| K2 | shake it. Held, the sheet is pulled out by a hand, and let go harder |
| K3 | freeze: time stops, the fold stays, and is a fixed wave. Again: let go |
| E1 | the chord: 1 to 7, or in turn |
| E2 | stiffness: loose, many small folds, bright; stiff, one wide fold, dark |
| E3 | speed: the cloth's own time, from a slow swell to a flutter |
| K1 + E1 | page |
| K1 + E2 | how long it rings |
| K1 + E3 | the wind |
| K1 + K2 | all the pegs off, the sheet falls; again, it is hoisted |
| K1 + K3 | another thread |

| page | E1 | E2 | E3 |
|---|---|---|---|
| the sheet | chord | stiffness | speed |
| what it is made of | the cloth: silk, cotton, canvas, rubber, chain | the thread: ring, eight, weave, spiral, rows, hem | the pegs: all on, swags, one sag, corners, left, right, middle, all off |
| the wave | tone | width | room |
| the notes | chord | choose a line | change it |

K2, K3 and K1's combinations are the same on every page.

**The sheet page** is the first. The sheet hangs from a line with a peg every so often (the white ticks along the top), the lighter the point the further it stands out, and the name of the chord playing is at the bottom right. The bright stitches on the cloth are the thread along which it is read.

![the sheet in the wind; the bright stitches are the thread along which it is read](screenshots/sheet.png)

**The thread** is the path along which the cloth is read. The same folds give
other harmonics along another path: the ring is the roundest, the weave and
the rows, which cross the sheet more often, the brightest; the hem is where
the cloth moves the most.

**The pegs.** Where one is off the cloth has slack, and slack is folds: that
sheet is never quite silent, even with no wind.

Here some pegs are off, and the sheet sags between those left.

![pegs taken off: the sheet sags between those left](screenshots/pegs.png)

**The cloth** is chosen on the second page. Here is silk in the same wind as the first picture: it folds differently, and so it sounds differently.

![silk, in the same wind](screenshots/silk.png)

**The wave page** shows what is heard: the line is the wave as it is now, the lines behind it are the waves just before, and the bars under it are its harmonics, the first on the left. The thread is named at the top left and the chord at the top right; under it are the tone, the width and the room.

![the wave heard, in front of those before it, and its harmonics](screenshots/wave.png)

**The notes.** A chord held, an arpeggio on the clock, both, or only what you
play on a keyboard. The chords go round (1 6 3 7, and others) in the root and
scale you choose. A note plucked or played also takes hold of the sheet, low
notes on the left: *touch* says how much.

On the notes page, each line on the left is a voice: its note, and the wave it reads from the sheet. On the right are the settings of the notes (play, chord, change, turn, root, scale, voicing); the lit one is the one E3 changes, and E2 chooses it.

![the notes: each voice is a reader of the sheet](screenshots/notes.png)

## Grid

The grid is the sheet: a light is how far that point stands out, live. Press
and the cloth goes in, and stays in for as long as you hold; let go and it
springs back. Two fingers not too far apart pinch it, and a fold comes up
between them.

**128**

| row | |
|---|---|
| 1 | the pegs: off, on |
| 2 to 7 | the sheet |
| 8 | the notes of the scale: press several to make your own chord, press again to take one out. Dim: the scale and the chord playing; bright: yours |
| K1 + row 8 | 1 to 7: the chords; 8: in turn; 10 to 15: the threads; 16: freeze |

With *grid's row of notes* on **play** (PARAMS), row 8 plays instead, for as
long as a key is held. A chord made by hand stays until you choose another.

**64**: the same, a key for two columns and two pegs; eight notes in row 8;
K1 + row 8: the seven chords, and freeze.

**256**: rows 1 to 8, the pegs and the sheet, a key a point. Row 9: the five
cloths, the six threads (7 to 12), all the pegs, shake, freeze. Row 10: the
chords, in turn and 1 to 7. Rows 11 to 16: a keyboard in the scale, three
steps higher each row.

## Arc

| ring | turns | shows |
|---|---|---|
| 1 | stiffness | the wave heard, once round |
| 2 | speed | a hand going round at the cloth's pace; its trail is as bright as the sound was |
| 3 | the wind | where it blows to, as wide as it is strong, lit by the gusts |
| 4 | how long it rings | the harmonics, the first at the top, both ways down |

While a ring is turned it shows its value. An arc of 2 has the first two.

## Knobs

A Midi Fighter Twister as it leaves the factory, or the **knobs** of distaff
(the devices button). The rings follow what changes elsewhere.

| bank | turn | press |
|---|---|---|
| 1 | stiffness, speed, rings for, wind / where to, gusts, shake strength, touch / tone, width, room, tail / sub, attack, release, level | the first row: shake, freeze, pegs off or on, another thread; the others show their value |
| 2 | the sixteen columns of the sheet, pulled out | its peg |
| 3 | root, scale, voicing, voices / plays, arpeggio, its rate, how long they last / the six voices' levels, shaken every, change every | shows its value |
| 4 | | in turn and chords 1 to 7 / the five cloths, shake, pegs, freeze |

## Faders

A 16n, or the **faders** of distaff. Each fader is a column of the sheet:
raise it and that column is held out, at the bottom it is free. In PARAMS,
*16 faders* makes them the levels of the voices and of the sound, or the
sixteen first knobs; these act once they have passed the value they change.

## MIDI keyboard

Any port and channel, or those you choose. Eight notes, over the chord or
alone (*plays*: keys only). Velocity is how loud, and how hard the note pushes
the sheet. The mod wheel is the wind, aftertouch leans on the cloth, the bend
and the pedal do what they do.

## Parameters

- **the sheet**: cloth, stiffness, speed, rings for, wind, where it blows to,
  gusts, thread, freeze
- **what shakes it**: shake strength, shaken every (beats), notes take hold,
  shake (to map)
- **the pegs**: pegs (a pattern), each peg, columns held
- **the notes**: plays, chord, change every, chords in turn, root, scale,
  voicing, voices, attack, release, arpeggio, its notes, they last
- **the sound**: tone, width, room, room's tail, sub, level, voices' levels
- **keyboard, grid, faders**: midi in, channel, keys' attack, bend range,
  grid's row of notes, grid's push, 16 faders, arc speed

All of them can be mapped and are kept in a PSET. How you left it is kept in
`dust/data/drap/` and is there the next time.

## How it works

**The cloth** is 16 x 8 masses. Springs tie each one to its neighbours and to
the place where it hangs, with a little stiffness against bending, a little
friction, and a pull that grows with the fold, as cloth does not stretch. *Speed*
is the frequency of its slowest mode, 0.1 to 6 Hz; nothing in it is let go
faster than 14 Hz. *Stiffness* is how far a push is felt, from half a step to
nine. The wind is four waves running over the sheet, long ones and short ones,
under gusts: a loose sheet follows them all, a stiff one only the long ones.

**The shape** is read at 128 places of the closed thread, forty times a
second, and sent to the engine. Two tables take the shapes in turn and the
readers fade from one to the other, so no step is heard. Each shape is also
kept with a half, a quarter and an eighth of its harmonics, and a high note
reads the one it has room for.

**The loudness** follows the cloth, softly: ten times less movement is half
the level. A ripple is already music, a storm is not a wall.

**Measured** in distaff. One note with the cloth still: what is not a
harmonic is 58 dB or more under the note up to 660 Hz, 48 dB at 2600 Hz (with
the tone fully open, 44 dB at 660 Hz and 35 dB above). The forty shapes a second leave sidebands 51 dB under it at the first settings,
33 dB at the fastest. Level: RMS 0.09 at first, 0.05 to 0.13 from a stiff
sheet to a storm, peaks under 0.7. The engine takes 2 to 4.5 % of the audio
thread of a desktop computer.

Sources:

- Bill Verplank, Max Mathews, Rob Shaw,
  [Scanned Synthesis](http://ccrma.stanford.edu/~verplank/S2S/ScannedSynthesis.PDF),
  ICMC 2000: the idea, the slow object, the closed path, strings and a plate
  read along a double spiral, and what freezing one takes away.
- Csound's [scanu](https://csound.com/docs/manual/scanu.html) and
  [scans](https://csound.com/docs/manual/scans.html), by Paris Smaragdis: an
  object on one side, readers with paths of their own on the other.
- Richard Boulanger and John ffitch,
  [Scanned Synthesis Then & Now](https://csound.com/icsc2022/proceedings/Scanned%20Synthesis%20Then%20&%20Now%20%E2%80%93%20The%20Design%20and%20Enhancement%20of%20Csound%E2%80%99s%20Scanned%20Opcodes.pdf),
  Csound conference, 2022: the raw sound is bright, and asks for a filter after it.

## Not tried

It was made and tested in distaff, with its virtual grid, arc, knobs, faders
and keyboard. A real norns, and the real devices, were not tried.

## Licence

MIT.
