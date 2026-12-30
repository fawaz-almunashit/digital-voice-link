%% ========================================================================
%  voice_link.m
%  End-to-end digital audio link:
%    sampling -> PCM (mu-law) -> line coding -> BPSK / QPSK modulation
%    -> AWGN channel -> matched-filter (correlator) receiver -> PCM decoding
%
%  Two-student project for the Communication Systems course, Taif University.
%
%  Base MATLAB only (no toolboxes). Every figure is saved in results/,
%  the audio files as .wav, and the printed output in results/results_log.txt
%  ========================================================================
clear; close all; clc;
rng(2035);                                    % reproducible results
outdir = 'results';
if ~exist(outdir, 'dir'), mkdir(outdir); end
logf = fullfile(outdir, 'results_log.txt');
if exist(logf, 'file'), delete(logf); end
diary(logf);
set(groot, 'defaultAxesFontSize', 11, 'defaultLineLineWidth', 1.2);
Qf = @(x) 0.5*erfc(x/sqrt(2));                % Gaussian tail Q(x)   (Ch. 5)
dB = @(x) 10*log10(x);
tstart = tic;
fprintf('==== Digital audio link: Communication Systems project ====\n\n');

%% 1. Sampling and aliasing (Ch. 4, Example 4.7)
fs1 = 10e3;  Ts1 = 1/fs1;
t   = 0:1e-6:1e-3;                            % "continuous" time axis, 1 ms
k   = 0:round(1e-3/Ts1);                      % sample index
ftone  = [3e3 7e3 9e3 13e3];
falias = abs(ftone - fs1*round(ftone/fs1));   % folded frequency
newfig('Fig 1 - Sampling and aliasing', [60 60 980 430]);
plot(t*1e3, cos(2*pi*3e3*t), 'b'); hold on;
plot(t*1e3, cos(2*pi*7e3*t), 'r--');
stem(k*Ts1*1e3, cos(2*pi*3e3*k*Ts1), 'k', 'filled');
grid on; xlabel('t (ms)'); ylabel('amplitude'); ylim([-1.3 1.3]);
title('f_s = 10 kHz: a 3 kHz tone and a 7 kHz tone give identical samples');
legend('3 kHz tone', '7 kHz tone', 'samples, f_s = 10 kHz', 'Location', 'southoutside', 'Orientation', 'horizontal');
save_png(gcf, outdir, 'fig01_sampling_aliasing');
fprintf('1) Aliasing, fs = 10 kHz:\n');
for i = 1:numel(ftone)
    fprintf('   %5.1f kHz  ->  appears at %4.1f kHz\n', ftone(i)/1e3, falias(i)/1e3);
end

%% 2. Audio source and uniform quantization (Ch. 4)
try
    S = load('handel.mat');  x = S.y;  fs = S.Fs;     % audio clip shipped with MATLAB
    src = 'handel.mat (ships with MATLAB)';
catch
    fs = 8192;  tt = (0:4*fs-1)'/fs;                    % fallback if handel.mat is missing
    x  = 0.6*sin(2*pi*440*tt).*exp(-4*mod(tt, 0.5)) + 0.15*randn(size(tt));
    src = 'synthetic test signal';
end
x  = x(1:4*fs);  x = x(:)/max(abs(x));                 % 4 s, peak = full scale
xp = 1;  Px = mean(x.^2);
q_idx = @(v, nb) min(max(floor((v + xp)/(2*xp/2^nb)), 0), 2^nb - 1);   % level index 0..L-1
q_val = @(m, nb) -xp + (m + 0.5)*(2*xp/2^nb);                          % mid-rise level
mu   = 255;
mu_c = @(v) sign(v).*log(1 + mu*abs(v))/log(1 + mu);                   % compressor
mu_e = @(v) sign(v).*((1 + mu).^abs(v) - 1)/mu;                        % expander
fprintf('\n2) Source: %s, fs = %d Hz, %d samples (%.1f s)\n', src, fs, numel(x), numel(x)/fs);
fprintf('   Peak-to-rms (crest) factor = %.1f dB\n', dB(1/Px));

% 3-bit quantization of a short segment, to show the staircase and the error
n3 = 3;  D3 = 2*xp/2^n3;
seg = round(1.20*fs) + (0:round(0.012*fs));
xs  = x(seg);  xq3 = q_val(q_idx(xs, n3), n3);
ts  = (0:numel(seg)-1)/fs*1e3;
newfig('Fig 2 - Uniform quantization', [60 60 980 560]);
subplot(2,1,1);
plot(ts, xs, 'b.-'); hold on; stairs(ts, xq3, 'r', 'LineWidth', 1.6);
for lv = q_val(0:2^n3-1, n3), plot(ts([1 end]), [lv lv], ':', 'Color', [0.6 0.6 0.6]); end
grid on; ylabel('amplitude'); ylim([-1.05 1.05]);
title(sprintf('3-bit uniform PCM: L = 8 levels, step \\Delta = %.3f', D3));
legend('samples x[k]', 'quantized x_q[k]', 'Location', 'northeast');
subplot(2,1,2);
stem(ts, xs - xq3, 'k', 'filled'); hold on;
plot(ts([1 end]),  [D3 D3]/2, 'r--', ts([1 end]), -[D3 D3]/2, 'r--');
grid on; xlabel('t (ms)'); ylabel('error e_q');
title('quantization error stays inside \pm\Delta/2');
save_png(gcf, outdir, 'fig02_quantization');

% SQNR versus number of bits
nbits = 2:12;
tt = (0:19999)'/2e4;  sfull = sin(2*pi*137.31*tt);      % full-scale test sinusoid
[sq_sin, sq_aud, sq_mu] = deal(zeros(size(nbits)));
for i = 1:numel(nbits)
    nb = nbits(i);
    e = sfull - q_val(q_idx(sfull, nb), nb);   sq_sin(i) = dB(mean(sfull.^2)/mean(e.^2));
    e = x - q_val(q_idx(x, nb), nb);           sq_aud(i) = dB(Px/mean(e.^2));
    xr = mu_e(q_val(q_idx(mu_c(x), nb), nb));  sq_mu(i)  = dB(Px/mean((x - xr).^2));
end
newfig('Fig 3 - SQNR vs bits', [60 60 900 520]);
plot(nbits, 1.76 + 6.02*nbits, 'k-', 'LineWidth', 1.6); hold on;
plot(nbits, sq_sin, 'bo', 'MarkerFaceColor', 'b', 'MarkerSize', 7);
plot(nbits, sq_aud, 'rs-', 'MarkerFaceColor', 'r');
plot(nbits, sq_mu, 'g^-', 'Color', [0 0.55 0], 'MarkerFaceColor', [0 0.55 0]);
grid on; xlabel('bits per sample n'); ylabel('SQNR (dB)');
title('Each extra bit adds 6 dB of SQNR');
legend('theory, full-scale sinusoid: 1.76 + 6.02n', 'simulated full-scale sinusoid', ...
       'audio, uniform quantizer', 'audio, \mu-law (\mu = 255)', 'Location', 'northwest');
save_png(gcf, outdir, 'fig03_sqnr_vs_bits');
i8 = find(nbits == 8);
fprintf('   SQNR at n = 8: sinusoid %.2f dB (theory %.2f dB), audio uniform %.2f dB, audio mu-law %.2f dB\n', ...
        sq_sin(i8), 1.76 + 6.02*8, sq_aud(i8), sq_mu(i8));
fprintf('   Slope of the sinusoid curve (n = 6..12): %.2f dB per bit\n', ...
        (sq_sin(end) - sq_sin(nbits == 6))/(12 - 6));

%% 3. Companding: mu-law (Ch. 4)
lev = -60:2:0;  [sq_u, sq_m] = deal(zeros(size(lev)));
for i = 1:numel(lev)
    s  = 10^(lev(i)/20)*sfull;
    e  = s - q_val(q_idx(s, 8), 8);              sq_u(i) = dB(mean(s.^2)/mean(e.^2));
    sr = mu_e(q_val(q_idx(mu_c(s), 8), 8));      sq_m(i) = dB(mean(s.^2)/mean((s - sr).^2));
end
newfig('Fig 4 - mu-law companding', [60 60 1100 470]);
subplot(1,2,1);
xx = linspace(0, 1, 500);
plot(xx, xx, 'k'); hold on;
for m = [10 100 255], plot(xx, log(1 + m*xx)/log(1 + m)); end
grid on; axis square; xlabel('normalised input |x|'); ylabel('compressed output |y|');
title('\mu-law compressor');
legend('\mu = 0 (uniform)', '\mu = 10', '\mu = 100', '\mu = 255', 'Location', 'southeast');
subplot(1,2,2);
plot(lev, 1.76 + 6.02*8 + lev, 'k--'); hold on;
plot(lev, sq_u, 'ro-', 'MarkerFaceColor', 'r', 'MarkerSize', 4);
plot(lev, sq_m, 'g^-', 'Color', [0 0.55 0], 'MarkerFaceColor', [0 0.55 0], 'MarkerSize', 4);
grid on; xlabel('sinusoid level relative to full scale (dB)'); ylabel('SQNR (dB)');
title('8-bit PCM: SQNR versus input level');
legend('uniform, theory 49.9 dB + level', 'uniform, simulated', '\mu-law, simulated', 'Location', 'southeast');
ylim([-10 55]);
save_png(gcf, outdir, 'fig04_mulaw_companding');
flat = lev(abs(sq_m - max(sq_m)) <= 3);
fprintf('\n3) mu-law (mu = 255, 8 bits): SQNR %.1f..%.1f dB from %d dB to 0 dB input level\n', ...
        min(sq_m(lev >= min(flat))), max(sq_m), min(flat));
fprintf('   At -40 dB: uniform %.1f dB, mu-law %.1f dB\n', sq_u(lev == -40), sq_m(lev == -40));

%% 4. PCM encoding of the audio: 8-bit mu-law, bit stream
nb = 8;
idx_tx  = q_idx(mu_c(x), nb);                              % 0..255
bits_tx = reshape(double(dec2bin(idx_tx, nb).' == '1'), [], 1);   % MSB first
x_pcm   = mu_e(q_val(idx_tx, nb));
snr_pcm = dB(Px/mean((x - x_pcm).^2));
Rb = nb*fs;
fprintf('\n4) PCM: n = %d bits, fs = %d Hz -> Rb = %d bit/s, %d bits in 4 s\n', nb, fs, Rb, numel(bits_tx));
fprintf('   Audio SNR after mu-law PCM (no channel errors): %.2f dB\n', snr_pcm);
fprintf('   Null-to-null bandwidth: BPSK 2Rb = %.1f kHz, QPSK 2Rs = %.1f kHz\n', 2*Rb/1e3, Rb/1e3);

%% 5. Line coding (line-coding lecture: data 1 0 1 1 0 0 1 0)
b  = [1 0 1 1 0 0 1 0];  nsb = 100;
tb = (0:numel(b)*nsb)/nsb;
w_uni = kron(b, ones(1, nsb));
w_nrz = kron(1 - 2*b, ones(1, nsb));                       % lecture: 0 = +, 1 = -
w_man = kron(2*b - 1, [ones(1, nsb/2) -ones(1, nsb/2)]);   % 1 = + then -, 0 = - then +
a_ami = b.*(-1).^(cumsum(b) + 1);                          % 1s alternate, first +
w_ami = kron(a_ami, ones(1, nsb));
codes = {w_uni, w_nrz, w_man, w_ami};
names = {'Unipolar NRZ', 'Polar NRZ-L (0 = +, 1 = -)', 'Manchester (1 = + then -)', 'Bipolar AMI'};
newfig('Fig 5 - Line codes', [60 60 980 640]);
for i = 1:4
    subplot(4,1,i);
    stairs(tb, [codes{i} codes{i}(end)], 'b', 'LineWidth', 1.6); hold on;
    for j = 1:numel(b)-1, plot([j j], [-1.4 1.4], ':', 'Color', [0.6 0.6 0.6]); end
    ylim([-1.4 1.4]); xlim([0 numel(b)]); set(gca, 'XTick', 0:numel(b), 'YTick', [-1 0 1]); grid on;
    if i == 1
        for j = 1:numel(b), text(j - 0.5, 1.2, num2str(b(j)), 'HorizontalAlignment', 'center', 'FontWeight', 'bold'); end
        title(['Line codes for the data 1 0 1 1 0 0 1 0:  ' names{i}]);
    else
        title(names{i});
    end
end
xlabel('time (bit periods T_b)');
save_png(gcf, outdir, 'fig05_line_codes');

% Power spectral density of the line codes (averaged periodogram, random data)
Nb = 32768;  nsp = 16;  Lb = 64;  Lseg = Lb*nsp;  nseg = Nb/Lb;
bb = randi([0 1], 1, Nb);
p_nrz = kron(2*bb - 1, ones(1, nsp));
p_man = kron(2*bb - 1, [ones(1, nsp/2) -ones(1, nsp/2)]);
p_ami = kron(bb.*(-1).^(cumsum(bb) + 1), ones(1, nsp));
psd = @(w) mean(abs(fft(reshape(w, Lseg, nseg))).^2, 2)/Lseg;
fr  = (0:Lseg-1)'*nsp/Lseg;  keep = fr <= 3;                % frequency in units of Rb
P1 = psd(p_nrz);  P2 = psd(p_man);  P3 = psd(p_ami);  pk = max(P1);
newfig('Fig 6 - Line code spectra', [60 60 900 480]);
plot(fr(keep), P1(keep)/pk, 'b'); hold on;
plot(fr(keep), P2(keep)/pk, 'r');
plot(fr(keep), P3(keep)/pk, 'Color', [0 0.55 0]);
grid on; xlabel('frequency f / R_b'); ylabel('normalised PSD');
title('Spectra of the line codes (simulated, random data)');
legend('Polar NRZ: first null at R_b', 'Manchester: no dc, first null at 2R_b', ...
       'AMI: no dc, null at R_b', 'Location', 'northeast');
save_png(gcf, outdir, 'fig06_line_code_spectra');
fprintf('\n5) Line codes: PSD at dc / peak -> NRZ %.2f, Manchester %.3f, AMI %.3f\n', ...
        P1(1)/max(P1), P2(1)/max(P2), P3(1)/max(P3));

%% 6. ASK, FSK and BPSK waveforms (Ch. 6: data 0 1 1 0 1)
d = [0 1 1 0 1];  nsk = 400;  tk = (0:numel(d)*nsk - 1)/nsk;
md = kron(d, ones(1, nsk));
ask  = md.*cos(2*pi*3*tk);                                 % on-off keying
fsk  = cos(2*pi*(2 + 2*md).*tk);                           % bit 0 -> 2 cycles, bit 1 -> 4 cycles
bpsk = cos(2*pi*3*tk + pi*md);                             % 0 deg for 0, 180 deg for 1
wav = {md, ask, fsk, bpsk};  lab = {'data', 'ASK', 'FSK', 'BPSK'};
newfig('Fig 7 - Digital keying', [60 60 980 620]);
for i = 1:4
    subplot(4,1,i); plot(tk, wav{i}, 'b'); hold on;
    for j = 1:numel(d)-1, plot([j j], [-1.3 1.3], ':', 'Color', [0.6 0.6 0.6]); end
    ylim([-1.3 1.3]); grid on; ylabel(lab{i});
    if i == 1
        for j = 1:numel(d), text(j - 0.5, 1.15, num2str(d(j)), 'HorizontalAlignment', 'center', 'FontWeight', 'bold'); end
        title('Keying the carrier with the data 0 1 1 0 1');
    end
end
xlabel('time (bit periods T_b)');
save_png(gcf, outdir, 'fig07_ask_fsk_bpsk');

%% 7. Matched filter (Ch. 5, Example 1: A = 2 V, T = 1 ms, N0 = 1e-3 V^2/Hz)
A = 2;  T = 1e-3;  N0 = 1e-3;  nsm = 1000;  dt = T/nsm;
s = A*ones(1, nsm);  h = fliplr(s);                         % h(t) = s(T - t), k = 1
E = sum(s.^2)*dt;
z  = conv(s, h)*dt;  tz = (0:numel(z) - 1)*dt;
r  = s + sqrt(N0/(2*dt))*randn(1, nsm);                     % white noise, PSD N0/2
zr = conv(r, h)*dt;
ntr = 4000;  nz = (sqrt(N0/(2*dt))*randn(ntr, nsm))*h(:)*dt;  % noise part of z(T)
var_sim = var(nz);  var_th = N0/2*E;
snr_sim = E^2/var_sim;  snr_th = 2*E/N0;
zT = E + nz;  s0 = sqrt(var_th);
edges = linspace(E - 4.5*s0, E + 4.5*s0, 41);  cnt = histc(zT, edges);
cnt = cnt(1:end-1)/(numel(zT)*(edges(2) - edges(1)));  ctr = (edges(1:end-1) + edges(2:end))/2;
newfig('Fig 8 - Matched filter', [60 60 1000 470]);
subplot(1,2,1);
plot(tz*1e3, zr*1e3, 'Color', [0.95 0.55 0.2]); hold on;
plot(tz*1e3, z*1e3, 'b', 'LineWidth', 2);
plot(T*1e3, E*1e3, 'ko', 'MarkerFaceColor', 'k');
grid on; xlabel('t (ms)'); ylabel('z(t)  (\times 10^{-3})');
title(sprintf('output z(t) peaks at t = T: z(T) = E = %.0f \\times 10^{-3}', E*1e3));
legend('one noisy pulse', 'noise-free', 'sample at t = T', 'Location', 'southoutside', 'Orientation', 'horizontal');
subplot(1,2,2);
bar(ctr*1e3, cnt/1e3, 1, 'FaceColor', [0.75 0.82 0.95], 'EdgeColor', [0.5 0.6 0.8]); hold on;
zz = linspace(edges(1), edges(end), 300);
plot(zz*1e3, exp(-(zz - E).^2/(2*var_th))/sqrt(2*pi*var_th)/1e3, 'r', 'LineWidth', 2);
grid on; xlabel('z(T)  (\times 10^{-3})'); ylabel('probability density  (\times 10^{3})');
title(sprintf('z(T) over %d noisy pulses: \\sigma_0^2 = %.2e (theory %.1e)', ntr, var_sim, var_th));
legend('simulated', 'theory N(E, N_0E/2)', 'Location', 'southoutside', 'Orientation', 'horizontal');
save_png(gcf, outdir, 'fig08_matched_filter');
fprintf('\n7) Matched filter: E = %.1e, sigma0^2 sim %.3e (theory %.3e), (S/N)_T sim %.2f = %.2f dB (theory %.0f = %.2f dB)\n', ...
        E, var_sim, var_th, snr_sim, dB(snr_sim), snr_th, dB(snr_th));

%% 8. Bit error rate in AWGN: BPSK, QPSK, coherent BFSK, OOK (Ch. 5-6)
ebn0 = 0:1:10;  ns = 16;  fc = 4;                           % 16 samples, 4 carrier cycles per symbol
schemes = {'BPSK', 'QPSK', 'BFSK', 'OOK'};
ber = zeros(numel(schemes), numel(ebn0));
for i = 1:numel(schemes)
    ber(i, :) = ber_sim(schemes{i}, ebn0, ns, fc, 4e6, 300);
end
th_anti = Qf(sqrt(2*10.^(ebn0/10)));                       % BPSK, QPSK
th_orth = Qf(sqrt(10.^(ebn0/10)));                         % coherent BFSK, OOK
newfig('Fig 9 - BER', [60 60 900 600]);
semilogy(ebn0, th_anti, 'k-', 'LineWidth', 1.6); hold on;
semilogy(ebn0, th_orth, 'k--', 'LineWidth', 1.6);
mk = {'bo', 'rs', 'g^', 'md'};
for i = 1:numel(schemes)
    semilogy(ebn0, ber(i, :), mk{i}, 'MarkerSize', 8, 'LineWidth', 1.4);
end
grid on; ylim([1e-6 0.5]); xlabel('E_b / N_0 (dB)'); ylabel('bit error rate');
title('BER with a coherent matched-filter receiver: simulation vs theory');
legend('theory Q(\surd(2E_b/N_0)): BPSK, QPSK', 'theory Q(\surd(E_b/N_0)): BFSK, OOK', ...
       'BPSK simulated', 'QPSK simulated', 'BFSK simulated', 'OOK simulated', 'Location', 'southwest');
save_png(gcf, outdir, 'fig09_ber_vs_ebn0');
fprintf('\n8) BER (simulated | theory):\n   Eb/N0 ');
fprintf('%9s ', schemes{:}); fprintf('| %9s %9s\n', 'Q(2Eb/N0)', 'Q(Eb/N0)');
for k = 1:numel(ebn0)
    fprintf('   %3d dB', ebn0(k)); fprintf(' %9.2e', ber(:, k)); fprintf(' | %9.2e %9.2e\n', th_anti(k), th_orth(k));
end

% QPSK constellation at the matched-filter output
newfig('Fig 10 - QPSK constellation', [60 60 1000 470]);
cpts = [4 10];
for i = 1:2
    [~, zI, zQ] = link('QPSK', randi([0 1], 1, 4000), cpts(i), ns, fc);
    subplot(1,2,i);
    plot(zI, zQ, '.', 'Color', [0.2 0.4 0.8], 'MarkerSize', 6); hold on;
    plot([1 -1 -1 1], [1 1 -1 -1], 'r+', 'MarkerSize', 16, 'LineWidth', 2.5);
    plot([-2.5 2.5], [0 0], 'k-', [0 0], [-2.5 2.5], 'k-', 'LineWidth', 0.5);
    axis equal; axis([-2.5 2.5 -2.5 2.5]); grid on;
    xlabel('in-phase z_I'); ylabel('quadrature z_Q');
    title(sprintf('QPSK, E_b/N_0 = %d dB', cpts(i)));
end
save_png(gcf, outdir, 'fig10_qpsk_constellation');

%% 9. End to end: the audio through QPSK + AWGN
ebv = [12 8 4 0];
[ber_e2e, snr_e2e] = deal(zeros(size(ebv)));
xr_all = zeros(numel(x), numel(ebv));
for i = 1:numel(ebv)
    bh  = link('QPSK', bits_tx.', ebv(i), ns, fc);
    ber_e2e(i) = mean(bh(:) ~= bits_tx);
    idx_rx = reshape(bh, nb, []).'*(2.^(nb-1:-1:0)).';      % bits back to level index
    xr = mu_e(q_val(idx_rx, nb));
    xr_all(:, i) = xr;
    snr_e2e(i) = dB(Px/mean((x - xr).^2));
    audiowrite(fullfile(outdir, sprintf('audio_rx_EbN0_%02ddB.wav', ebv(i))), xr, fs);
end
audiowrite(fullfile(outdir, 'audio_original.wav'), x, fs);
audiowrite(fullfile(outdir, 'audio_pcm_mulaw_8bit.wav'), x_pcm, fs);
ta = (0:numel(x) - 1)/fs;
newfig('Fig 11 - Received audio', [60 60 1000 700]);
subplot(numel(ebv) + 1, 1, 1); plot(ta, x, 'Color', [0 0.45 0.2]); ylim([-1 1]); grid on;
ylabel('original', 'Rotation', 0, 'HorizontalAlignment', 'right');
title('Audio after the complete link (8-bit \mu-law PCM, QPSK, AWGN)');
for i = 1:numel(ebv)
    subplot(numel(ebv) + 1, 1, i + 1); plot(ta, xr_all(:, i), 'b'); ylim([-1 1]); grid on;
    ylabel(sprintf('%d dB', ebv(i)), 'Rotation', 0, 'HorizontalAlignment', 'right');
    text(3.98, 0.62, sprintf('BER = %.1e,  SNR = %.1f dB', ber_e2e(i), snr_e2e(i)), ...
         'HorizontalAlignment', 'right', 'BackgroundColor', 'w', 'FontSize', 10);
end
xlabel('t (s)');
save_png(gcf, outdir, 'fig11_received_audio');

newfig('Fig 12 - Output SNR', [60 60 900 480]);
yyaxis left;  bar(ebv, snr_e2e, 0.5, 'FaceColor', [0.2 0.45 0.8]); ylabel('audio SNR at the output (dB)');
hold on; plot([-2 14], [snr_pcm snr_pcm], 'k--');
yyaxis right;
nzb = ber_e2e > 0;
plot(ebv(nzb), ber_e2e(nzb), 'ro-', 'MarkerFaceColor', 'r', 'LineWidth', 1.6);
set(gca, 'YScale', 'log');  ylim([1e-5 1]);  ylabel('bit error rate');
if any(~nzb)
    text(ebv(~nzb), 2e-5*ones(1, nnz(~nzb)), 'no bit errors', 'HorizontalAlignment', 'center', ...
         'Color', 'r', 'FontWeight', 'bold');
end
xlim([-2 14]); grid on; xlabel('E_b / N_0 (dB)');
title(sprintf('Output audio SNR rises to the PCM limit (%.1f dB) once bit errors vanish', snr_pcm));
save_png(gcf, outdir, 'fig12_output_snr');

fprintf('\n9) End to end (4 s of audio, %d bits per run):\n', numel(bits_tx));
fprintf('   Eb/N0   BER measured   BER theory    audio SNR\n');
for i = 1:numel(ebv)
    fprintf('   %3d dB    %9.2e     %9.2e    %6.2f dB\n', ebv(i), ber_e2e(i), Qf(sqrt(2*10^(ebv(i)/10))), snr_e2e(i));
end
fprintf('   PCM-only limit: %.2f dB\n', snr_pcm);

%% 10. Save everything
save(fullfile(outdir, 'results.mat'), 'ebn0', 'ber', 'th_anti', 'th_orth', 'nbits', 'sq_sin', 'sq_aud', ...
     'sq_mu', 'lev', 'sq_u', 'sq_m', 'ebv', 'ber_e2e', 'snr_e2e', 'snr_pcm', 'var_sim', 'snr_sim');
fprintf('\nDone in %.1f s. Figures, audio and log are in %s/\n', toc(tstart), outdir);
diary off;

%% ========================= local functions =============================
function fh = newfig(name, pos)
% New figure in the light theme (MATLAB Online may start in dark mode).
fh = figure('Name', name, 'Color', 'w', 'Position', pos);
try
    theme(fh, 'light');
catch
    try, fh.Theme = 'light'; catch, end
end
end

function save_png(fh, outdir, name)
% Save a figure as a 200-dpi PNG.
f = fullfile(outdir, [name '.png']);
if exist('exportgraphics') > 0 %#ok<EXIST>
    exportgraphics(fh, f, 'Resolution', 200);
else
    print(fh, f, '-dpng', '-r200');
end
end

function [bhat, zI, zQ] = link(scheme, b, EbN0dB, ns, fc)
% Modulator -> AWGN channel -> coherent correlator (matched filter) receiver.
% Symbol duration Ts = 1, Eb = 1, ns samples per symbol, fc carrier cycles per symbol.
b  = b(:).';
dt = 1/ns;  t = (0:ns-1)*dt;
c1 = sqrt(2)*cos(2*pi*fc*t);          % unit-energy in-phase basis
sq = -sqrt(2)*sin(2*pi*fc*t);         % unit-energy quadrature basis
c2 = sqrt(2)*cos(2*pi*(fc + 1)*t);    % second FSK tone, spacing 1/Ts (orthogonal)
N0 = 1/10^(EbN0dB/10);
sig = sqrt(N0/2/dt);                   % white noise with two-sided PSD N0/2
switch scheme
    case 'BPSK', tx = c1(:)*(2*b - 1);                              % +-sqrt(Eb)
    case 'OOK',  tx = c1(:)*(sqrt(2)*b);                            % average Eb = 1
    case 'BFSK', tx = c1(:)*(1 - b) + c2(:)*b;                      % 0 -> f1, 1 -> f2
    case 'QPSK', tx = c1(:)*(2*b(1:2:end) - 1) + sq(:)*(2*b(2:2:end) - 1);   % Es = 2Eb
end
rx = tx + sig*randn(size(tx));                                     % AWGN channel
zI = (c1*rx)*dt;  zQ = [];                                         % correlators
switch scheme
    case 'BPSK', bhat = zI > 0;
    case 'OOK',  bhat = zI > sqrt(2)/2;                             % midway threshold
    case 'BFSK', zQ = (c2*rx)*dt;  bhat = zQ > zI;
    case 'QPSK', zQ = (sq*rx)*dt;  bhat = zeros(1, 2*numel(zI));
                 bhat(1:2:end) = zI > 0;  bhat(2:2:end) = zQ > 0;
end
end

function ber = ber_sim(scheme, ebn0, ns, fc, maxbits, minerr)
% Monte Carlo BER: run until minerr errors or maxbits bits.
ber = zeros(size(ebn0));
for k = 1:numel(ebn0)
    ne = 0;  nt = 0;
    while ne < minerr && nt < maxbits
        b = randi([0 1], 1, 2e5);
        bhat = link(scheme, b, ebn0(k), ns, fc);
        ne = ne + sum(bhat ~= b);  nt = nt + numel(b);
    end
    ber(k) = ne/nt;
end
end
