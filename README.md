# Digital Voice Link over a Noisy Channel

A complete digital communication chain in MATLAB. Four seconds of audio are sampled, compressed, turned into bits, modulated, sent through noise, detected and turned back into sound, and every stage is checked against theory. A second part runs Manchester coding with clock recovery on an Arduino Uno.

![Bit error rate, simulation and theory](results/fig09_ber_vs_ebn0.png)

## The chain

```mermaid
%%{init: {"flowchart": {"rankSpacing": 32, "nodeSpacing": 32, "padding": 10}}}%%
flowchart TB
    subgraph TX[Transmitter]
        direction LR
        A[Audio<br>8,192 samples/s] --> B[μ-law PCM<br>65,536 bit/s] --> C[QPSK<br>modulator]
    end
    N[Noisy channel, AWGN]
    subgraph RX[Receiver]
        direction LR
        D[Matched filter<br>and decision] --> E[PCM decoder<br>and expander] --> F[Audio]
    end
    TX --> N --> RX
```

## The equations behind each stage

All of them are in [`matlab/voice_link.m`](matlab/voice_link.m), written without toolboxes. The section numbers below match the comments in the code.

| Stage | Equation | Section |
| --- | --- | --- |
| Aliasing | $`f_{\text{seen}} = \lvert f - f_s\,\text{round}(f/f_s)\rvert`$ | 1 |
| Quantization with $`n`$ bits | $`\Delta = 2x_p/2^n`$, and $`\text{SQNR} = 1.76 + 6.02\,n`$ dB for a full-scale sine | 2 |
| μ-law compressor, $`\mu = 255`$ | $`y = \text{sgn}(x)\,\dfrac{\ln(1+\mu\lvert x\rvert)}{\ln(1+\mu)}`$ | 3 |
| Bit rate | $`R_b = n f_s = 8 \times 8{,}192 = 65{,}536`$ bit/s | 4 |
| QPSK signal, two bits per symbol | $`s(t) = a_I\sqrt2\cos(2\pi f_c t) - a_Q\sqrt2\sin(2\pi f_c t)`$, with $`a_I, a_Q = \pm1`$ | `link` |
| Noise in each sample | $`\sigma^2 = N_0/(2\,\Delta t)`$ | `link` |
| Matched filter | $`z_I = \int_0^{T} r(t)\,\sqrt2\cos(2\pi f_c t)\,dt`$, and the bit is 1 when $`z_I > 0`$ | `link`, 7 |
| Best possible output SNR | $`(S/N)_T = 2E/N_0`$ | 7 |
| Bit error rate, BPSK and QPSK | $`P_b = Q\left(\sqrt{2E_b/N_0}\right)`$ | 8 |
| Bit error rate, BFSK and OOK | $`P_b = Q\left(\sqrt{E_b/N_0}\right)`$ | 8 |

The complete receiver is a few lines, because a matched filter is a correlation with each carrier:

```matlab
rx = tx + sig*randn(size(tx));                % noisy channel
zI = (c1*rx)*dt;  zQ = (sq*rx)*dt;            % one correlator for each carrier
bhat(1:2:end) = zI > 0;  bhat(2:2:end) = zQ > 0;
```

## Results

Sending the 262,144 bits of the clip through the QPSK link:

| Eb/N0 | Measured bit error rate | Theory | Audio SNR at the output |
| --- | --- | --- | --- |
| 12 dB | no errors | 9.0&nbsp;×&nbsp;10⁻⁹ | 37.7 dB |
| 8 dB | 1.7&nbsp;×&nbsp;10⁻⁴ | 1.9&nbsp;×&nbsp;10⁻⁴ | 29.0 dB |
| 4 dB | 1.3&nbsp;×&nbsp;10⁻² | 1.3&nbsp;×&nbsp;10⁻² | 11.0 dB |
| 0 dB | 7.8&nbsp;×&nbsp;10⁻² | 7.9&nbsp;×&nbsp;10⁻² | 3.1 dB |

At 12 dB the output reaches the 37.7 dB limit set by the PCM itself: the channel costs no quality.

- **Quantization:** each extra bit adds 6.06 dB of signal-to-noise ratio (theory: 6.02 dB).
- **μ-law companding:** quality stays between 36 and 39 dB while the input level drops by 34 dB. For a signal at −40 dB, μ-law gives 34.0 dB against 9.3 dB for uniform PCM.
- **Matched filter:** 8.99 dB at the output against 9.03 dB in theory.
- **Modulation:** BPSK and QPSK follow Q(√(2Eb/N0)), while coherent BFSK and OOK need 3 dB more.

| μ-law companding | QPSK constellation |
| --- | --- |
| ![Companding](results/fig04_mulaw_companding.png) | ![Constellation](results/fig10_qpsk_constellation.png) |

![Received audio at four noise levels](results/fig11_received_audio.png)

## Manchester link on an Arduino

[`arduino/manchester_link`](arduino/manchester_link/manchester_link.ino) sends frames over a Manchester-coded line. A 1 is a falling edge in the middle of the bit and a 0 is a rising edge, so the line carries its own clock and is high exactly half of the time.

| Preamble | Start | Length | Data | Checksum |
| --- | --- | --- | --- | --- |
| `0xAA` | `0xAB` | 1 byte | up to 38 bytes | XOR of length and data |

The receiver never sees the transmitter's clock, and its own idea of the bit time $`T_b`$ is about 10% wrong. It recovers the real clock in three steps:

1. **Find it.** In the preamble, two edges that are 0.75 to 1.25 bit times apart are both mid-bit edges. Their distance is the first estimate.
2. **Follow it.** Every mid-bit edge, $`\Delta t`$ after the last one, corrects the estimate: $`T_b \leftarrow T_b + (\Delta t - T_b)/4`$. Edges that come earlier than $`0.75\,T_b`$ lie between two bits and are ignored.
3. **Check it.** A bit without an edge in its middle is not valid Manchester code, so the frame is rejected. The checksum catches the remaining errors.

The board and its channel were run in the BenchTwin simulator. In the [recorded log](docs/manchester_serial_log.txt), all six clean frames were decoded and both corrupted frames were rejected. The sketch compiles for the Uno to 8,906 bytes of flash (27%).

## Run it

**MATLAB:** open the `matlab` folder and run `voice_link.m`. It needs no toolboxes, uses the `handel.mat` clip that ships with MATLAB and saves the figures, the audio files and the log in `matlab/results`.

**Arduino:** open `arduino/manchester_link/manchester_link.ino`, upload it to an Uno and open the Serial Monitor at 9600 baud.

---

Two-student project for the Communication Systems course, Taif University, 2026. Published by [Fawaz Saeed Al Munashit](https://github.com/fawaz-almunashit).
