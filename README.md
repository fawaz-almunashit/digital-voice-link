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

`arduino/manchester_link` sends frames with a preamble, start byte, length, data and checksum over a Manchester-coded line. The receiver never sees the transmitter's clock. It starts with a bit time that is about 10% off, recovers the real one from the mid-bit transitions and rejects frames with a coding error.

The board and its channel were run in the BenchTwin simulator. In the [recorded log](docs/manchester_serial_log.txt), all six clean frames were decoded and both corrupted frames were rejected. The sketch compiles for the Uno to 8,906 bytes of flash (27%).

## Run it

**MATLAB:** open the `matlab` folder and run `voice_link.m`. It needs no toolboxes, uses the `handel.mat` clip that ships with MATLAB and saves the figures, the audio files and the log in `matlab/results`.

**Arduino:** open `arduino/manchester_link/manchester_link.ino`, upload it to an Uno and open the Serial Monitor at 9600 baud.

---

Two-student project for the Communication Systems course, Taif University, 2026. Published by [Fawaz Saeed Al Munashit](https://github.com/fawaz-almunashit).
