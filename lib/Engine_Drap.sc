// Engine_Drap -- scanned synthesis: readers of a moving shape.
//
// The script solves a cloth and sends its shape along a closed thread, 128
// heights, thirty or forty times a second. A reader is an oscillator whose
// wave is that shape: it goes round it at the speed of its note. All of them
// read the same one, so one gesture moves the timbre of a whole chord.
//
// No step is heard from one shape to the next: the even shapes go to one
// table, the odd ones to another, and the readers fade between the two in
// the time of one shape. Only the table that is not heard is written.
//
// No aliasing: each shape is stored four times, the whole of it, then with
// half, a quarter, an eighth of its harmonics (half-band filters round the
// closed wave). A reader takes the fullest one its note has room for, and
// reads it with cubic interpolation. The 128 heights are two periods of the
// note (see lib/path.lua).
//
//   shape(gain, loud, h1..h128)   the heights, what to multiply them by, and
//                                 how loud the cloth is (0..1) for the sub
//   on(id, hz, vel, pan, attack, release, pluck)   a reader; pluck: the time
//                                 its note falls in (s), 0: it is held
//   off(id)   amp(id, vel)   hush()
//   sub(hz)                       the quiet sine under the chord
//   fade(s)                       the time between two shapes
//   bend(ratio) tone(hz) width(x) sublevel(x) room(x) tail(x) level(x)

Engine_Drap : CroneEngine {
	classvar <maxReaders = 14;
	var grp, bus, common, hand, room, tables, readers, order;
	var count = 0, lastShape = 0, period = 0.033;

	*new { arg context, doneCallback;
		^super.new(context, doneCallback);
	}

	*defs {
		^[
			// what every reader needs: the two tables, where between them, the bend
			SynthDef(\drap_hand, {
				Out.kr(\out.kr(0), [
					\even.kr(0), \odd.kr(0),
					Slew.kr(\x.kr(0), \rate.kr(33), \rate.kr(33)),
					\bend.kr(1).lag(0.03), \tone.kr(3000).lag(0.1), \width.kr(0.5).lag(0.1)
				]);
			}),

			SynthDef(\drap_reader, {
				var even, odd, x, bend, tone, width;
				var gate = \gate.kr(1), vel = \vel.kr(0.7).lag(0.05), pan = \pan.kr(0);
				var freq, level, size, from, env, drift, sig;
				#even, odd, x, bend, tone, width = In.kr(\hand.kr(0), 6);
				env = EnvGen.kr(Env.asr(\attack.kr(0.5).max(0.003), 1, \release.kr(1).max(0.01), [-2, -4]), gate, doneAction: 2);
				// a pluck falls away by itself, and is gone
				env = env * Select.kr(\pluck.kr(0) > 0, [1, EnvGen.kr(Env.perc(0.001, \pluck.kr(0).max(0.05) * 2.4, 1, -5),
					doneAction: (\pluck.kr(0) > 0) * 2)]);
				drift = LFNoise2.kr(0.3, 0.0012);
				freq = (\freq.kr(220) * bend * (1 + drift)).clip(8, 5000);
				// how many times to halve the 64 harmonics of half the note
				level = (freq / 640).max(0.5).log2.ceil.clip(0, 3);
				size = Select.kr(level, [128, 128, 64, 32]);
				from = Select.kr(level, [1, 132, 263, 330]);
				// two of them, a few cents apart, one each side
				sig = [-1, 1].collect { arg side;
					var ph = (Phasor.ar(0, freq * 0.5 * (1 + (side * 0.0022 * width)) * SampleDur.ir, 0, 1, 0) + Rand(0, 1)).wrap(0, 1) * size + from;
					var a = BufRd.ar(1, even, ph, 0, 4), b = BufRd.ar(1, odd, ph, 0, 4);
					a + (x * (b - a))
				};
				sig = LPF.ar(sig, (tone * (0.45 + (0.55 * env)) * (0.6 + (vel * 0.6)) * (freq / 220).pow(0.35)).clip(60, 16000));
				sig = sig * (env * vel * (220 / freq.max(60)).pow(0.3));
				Out.ar(\out.kr(0), Balance2.ar(sig[0], sig[1], pan) + (sig.reverse * (1 - width) * 0.4));
			}),

			SynthDef(\drap_room, {
				var dry = In.ar(\in.kr(0), 2);
				var sub = SinOsc.ar(\sub.kr(55).lag(0.2)) * (\sublevel.kr(0.3) * \loud.kr(0)).lag(0.15);
				var wet, fb, tap, times, g;
				dry = LeakDC.ar(dry);
				// eight delays into one another (a feedback delay network),
				// each a little adrift so the tail does not ring
				times = [0.0297, 0.0371, 0.0411, 0.0437, 0.0533, 0.0617, 0.0689, 0.0797];
				g = \tail.kr(3).max(0.2).lag(0.2);
				fb = LocalIn.ar(8);
				wet = HPF.ar(dry, 140);
				wet = AllpassC.ar(AllpassC.ar(wet, 0.02, [0.0047, 0.0053], 0.04), 0.03, [0.0129, 0.0117], 0.08);
				tap = times.collect { arg t, i;
					DelayC.ar(wet[i % 2] + fb[i], 0.12, (t - ControlDur.ir) + SinOsc.kr(0.13 + (i * 0.07), i, 0.00025))
						* (-6.9078 * t / g).exp
				};
				tap = OnePole.ar(tap, 0.35);
				fb = tap;
				// a Householder mix: every line into every other, no gain
				fb = fb - (Mix(fb) * 0.25);
				LocalOut.ar(LeakDC.ar(fb));
				wet = [tap[0] + tap[2] - tap[4] + tap[6], tap[1] + tap[3] - tap[5] + tap[7]];
				dry = dry + (wet * \room.kr(0.3).lag(0.1)) + sub;
				dry = (dry * \level.kr(1).lag(0.05)).tanh;
				Out.ar(\out.kr(0), Limiter.ar(LeakDC.ar(dry), 0.95, 0.005));
			})
		]
	}

	// half-band, round a closed wave, the points it looks at `d` apart
	*half { arg a, d;
		^((a * 0.5) + ((a.rotate(d) + a.rotate(d.neg)) * 0.28125)
			- ((a.rotate(3 * d) + a.rotate(-3 * d)) * 0.03125))
	}

	// the 364 numbers of a table: the shape with 64, 32, 16 and 8 harmonics,
	// each closed by the points the interpolation looks at past its ends
	*table { arg heights, gain;
		var w = Signal.newFrom(heights) * gain;
		var q = this.half(w, 1), e = this.half(q, 2), o = this.half(e, 4);
		e = Array.fill(64, { arg i; e[i * 2] });
		o = Array.fill(32, { arg i; o[i * 4] });
		^[w.last] ++ w ++ [w[0], w[1], q.last] ++ q ++ [q[0], q[1], e.last]
			++ e ++ [e[0], e[1], o.last] ++ o ++ [o[0], o[1]]
	}

	alloc {
		var s = context.server;
		Engine_Drap.defs.do(_.add);
		tables = [Buffer.alloc(s, 364), Buffer.alloc(s, 364)];
		bus = Bus.audio(s, 2);
		common = Bus.control(s, 6);
		readers = IdentityDictionary.new;
		order = List.new;
		s.sync;
		grp = Group.head(context.xg);
		hand = Synth.head(grp, \drap_hand, [\out, common, \even, tables[0], \odd, tables[1]]);
		room = Synth.after(grp, \drap_room, [\in, bus, \out, context.out_b]);
		s.sync;

		this.addCommand("shape", "ff" ++ String.fill(128, $f), { arg msg;
			var now = Main.elapsedTime, t;
			// two shapes in one breath: the table still heard is not touched
			if ((now - lastShape) > (period * 0.6)) {
				lastShape = now;
				t = Engine_Drap.table(msg[3..130], msg[1]);
				s.makeBundle(nil, {
					s.sendMsg(\b_setn, tables[count % 2].bufnum, 0, t.size, *t);
					hand.set(\x, count % 2);
					room.set(\loud, msg[2]);
				});
				count = count + 1;
			};
		});

		this.addCommand("on", "iffffff", { arg msg;
			var id = msg[1].asInteger, old = readers[id], syn;
			if (old.notNil) { old.set(\gate, 0) };
			while { order.size >= maxReaders } { order.removeAt(0).set(\release, 0.03, \gate, 0) };
			syn = Synth.tail(grp, \drap_reader, [\out, bus, \hand, common,
				\freq, msg[2], \vel, msg[3], \pan, msg[4], \attack, msg[5], \release, msg[6], \pluck, msg[7]]);
			readers[id] = syn;
			order.add(syn);
			syn.onFree { order.remove(syn); if (readers[id] === syn) { readers.removeAt(id) } };
		});
		this.addCommand("off", "i", { arg msg;
			var syn = readers.removeAt(msg[1].asInteger);
			if (syn.notNil) { syn.set(\gate, 0) };
		});
		this.addCommand("amp", "if", { arg msg;
			var syn = readers[msg[1].asInteger];
			if (syn.notNil) { syn.set(\vel, msg[2]) };
		});
		this.addCommand("hush", "", {
			readers.do { arg syn; syn.set(\gate, 0) };
			readers.clear;
		});
		this.addCommand("fade", "f", { arg msg;
			period = msg[1].clip(0.01, 0.2);
			hand.set(\rate, 1 / (period * 0.85));
		});
		[\bend, \tone, \width].do { arg k; this.addCommand(k, "f", { arg msg; hand.set(k, msg[1]) }) };
		[\sub, \sublevel, \room, \tail, \level].do { arg k;
			this.addCommand(k, "f", { arg msg; room.set(k, msg[1]) })
		};
	}

	free {
		if (room.notNil) { room.free; room = nil };
		if (grp.notNil) { grp.free; grp = nil };
		if (bus.notNil) { bus.free; bus = nil };
		if (common.notNil) { common.free; common = nil };
		if (tables.notNil) { tables.do(_.free); tables = nil };
	}
}
