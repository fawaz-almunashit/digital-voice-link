// =====================================================================
//  Manchester line coding on an Arduino Uno
//  Two-student project for the Communication Systems course, Taif University
// ---------------------------------------------------------------------
//  TRANSMITTER                          RECEIVER
//  D8  = NRZ data                       D11 = recovered NRZ data
//  D10 = bit clock (high in 1st half)   D12 = recovered clock
//  D9  = Manchester line                D13 = LED on when a frame is OK
//      = NOT(data XOR clock): bit 1 = high->low, bit 0 = low->high
//
//  Channel: BenchTwin runs one board at a time and does not feed a board's
//  own outputs back into its inputs, so the wire is modelled in software:
//  every edge put on D9 reaches the receiver 0-1.5 ms later (delay + jitter).
//  The receiver never sees the transmitter's clock. It is told Tb = 20 ms
//  (the transmitter uses 22 ms) and recovers the real bit time from the
//  mid-bit transitions: Manchester is self-clocking.
//  Frame: preamble 0xAA | start byte 0xAB | length | data | XOR checksum
// =====================================================================

// ------------------------- transmitter ------------------------------
const int PIN_DATA = 8;
const int PIN_LINE = 9;
const int PIN_CLK = 10;
const unsigned long HALF_MS = 11;  // half a bit: Tb = 22 ms, Rb = 45.5 bit/s

const char MSG[] = "COMM-2035";
int frameNo = 0;
long flipAtBit = -1;  // >= 0: the channel corrupts this bit of the frame
unsigned long nBits = 0, dataHigh = 0, lineHigh = 0;  // in half bits

// ------------------------- channel ----------------------------------
const long JITTER_US = 1500;  // each edge arrives 0-1.5 ms late
byte lineLevel = LOW;

// ------------------------- receiver ---------------------------------
const int PIN_RDATA = 11;
const int PIN_RCLK = 12;
const int PIN_OK = 13;
const float TB_OWN = 20000.0;  // us, the receiver's own idea of Tb

unsigned long edgeT[32];  // edges travelling on the channel
byte edgeL[32];
byte edgeHead = 0, edgeTail = 0;

const byte HUNT = 0, LOCKED = 1, SKIP = 2;
byte state = HUNT;
float Tb = TB_OWN;
unsigned long lastEdge = 0, lastMid = 0;
bool clkHigh = false;
byte shiftReg = 0;
bool started = false;
int bitsAfterStart = 0;
byte buf[40];
int nBytes = 0;
byte cur = 0;
int frames = 0, good = 0, rejected = 0;

void setLine(byte level) {  // drive D9 and send the edge down the channel
  digitalWrite(PIN_LINE, level);
  if (level == lineLevel) return;
  lineLevel = level;
  byte i = edgeHead & 31;
  edgeT[i] = micros() + random(0, JITTER_US);
  edgeL[i] = level;
  edgeHead++;
}

void resetFrame() {
  state = HUNT;
  Tb = TB_OWN;
  shiftReg = 0;
  started = false;
  bitsAfterStart = 0;
  nBytes = 0;
  cur = 0;
}

void printTotals() {
  Serial.print("   frames OK: ");
  Serial.print(good);
  Serial.print(", rejected: ");
  Serial.println(rejected);
}

void finishFrame() {
  byte n = buf[0];
  byte chk = n;
  for (int i = 1; i <= n; i++) chk ^= buf[i];
  bool ok = (chk == buf[n + 1]);
  Serial.print("RX frame ");
  Serial.print(frames);
  Serial.print(": recovered Tb = ");
  Serial.print(Tb / 1000.0, 2);
  Serial.print(" ms (own clock ");
  Serial.print(TB_OWN / 1000.0, 1);
  Serial.println(" ms)");
  Serial.print("   data: ");
  if (n == 1) {
    Serial.print("0x");
    Serial.print(buf[1], HEX);
    Serial.print(" = ");
    for (int i = 7; i >= 0; i--) Serial.print((buf[1] >> i) & 1);
  } else {
    Serial.print("\"");
    for (int i = 1; i <= n; i++) Serial.print((char)buf[i]);
    Serial.print("\"");
  }
  Serial.print(" | checksum ");
  Serial.println(ok ? "OK" : "WRONG");
  if (ok) {
    good++;
    digitalWrite(PIN_OK, HIGH);
  } else {
    rejected++;
  }
  printTotals();
  state = SKIP;
}

void pushBit(byte b) {
  digitalWrite(PIN_RDATA, b);
  if (!started) {  // look for the start byte 10101011
    shiftReg = (shiftReg << 1) | b;
    if (shiftReg == 0xAB) started = true;
    return;
  }
  cur = (cur << 1) | b;
  bitsAfterStart++;
  if (bitsAfterStart % 8 == 0) {
    buf[nBytes++] = cur;
    cur = 0;
    if (nBytes >= 2 && nBytes == buf[0] + 2) finishFrame();
    else if (nBytes >= 40) {
      Serial.println("RX: frame too long, rejected");
      rejected++;
      state = SKIP;
    }
  }
}

void midBit(unsigned long t, byte level) {
  lastMid = t;
  digitalWrite(PIN_RCLK, HIGH);
  clkHigh = true;
  pushBit(level == LOW ? 1 : 0);  // high->low = 1, low->high = 0
}

void handleEdge(unsigned long t, byte level) {
  unsigned long gap = t - lastEdge;
  lastEdge = t;
  if (state == SKIP) return;
  if (state == HUNT) {  // preamble: two edges one bit apart are mid-bit edges
    if (gap > 0.75 * Tb && gap < 1.25 * Tb) {
      state = LOCKED;
      frames++;
      digitalWrite(PIN_OK, LOW);
      Tb = gap;
      midBit(t, level);
    }
    return;
  }
  float dt = t - lastMid;
  if (dt < 0.75 * Tb) return;  // edge on a bit boundary: no data in it
  if (dt <= 1.25 * Tb) {       // the mid-bit transition: one data bit
    Tb += (dt - Tb) / 4;       // keep tracking the transmitter's clock
    midBit(t, level);
    return;
  }
  // a whole bit with no transition in its middle is not a Manchester symbol
  rejected++;
  Serial.print("RX frame ");
  Serial.print(frames);
  Serial.print(": CODE VIOLATION, bit ");
  if (started) Serial.print(16 + bitsAfterStart);
  else Serial.print("in the preamble");
  Serial.println(" has no mid-bit transition -> frame rejected");
  printTotals();
  state = SKIP;
}

void rxPoll() {
  unsigned long now = micros();
  while (edgeTail != edgeHead && (long)(now - edgeT[edgeTail & 31]) >= 0) {
    byte i = edgeTail & 31;  // this edge has arrived at the receiver
    edgeTail++;
    handleEdge(edgeT[i], edgeL[i]);
  }
  if (clkHigh && now - lastMid > Tb / 2) {
    digitalWrite(PIN_RCLK, LOW);
    clkHigh = false;
  }
  if (state != HUNT && now - lastEdge > 3 * Tb) {  // line quiet: frame over
    if (state == LOCKED) {
      Serial.println("RX: frame ended early, rejected");
      rejected++;
    }
    resetFrame();
  }
}

void wait(unsigned long ms) {  // transmitter waits, receiver keeps working
  unsigned long t0 = micros();
  rxPoll();
  while (micros() - t0 < ms * 1000UL) {
    delayMicroseconds(250);
    rxPoll();
  }
}

// ------------------------- transmitter code -------------------------
void sendBit(byte b) {
  byte first = b ? HIGH : LOW;
  byte second = b ? LOW : HIGH;  // the transition in the middle of the bit
  if ((long)nBits == flipAtBit) second = first;  // channel error: it is lost
  digitalWrite(PIN_DATA, b);
  digitalWrite(PIN_CLK, HIGH);
  setLine(first);
  wait(HALF_MS);
  digitalWrite(PIN_CLK, LOW);
  setLine(second);
  wait(HALF_MS);
  nBits++;
  dataHigh += b ? 2 : 0;
  lineHigh += first + second;
}

void sendByte(byte v) {
  for (int i = 7; i >= 0; i--) sendBit((v >> i) & 1);  // MSB first
}

void sendFrame(const byte *p, byte n) {
  nBits = dataHigh = lineHigh = 0;
  sendByte(0xAA);  // preamble 10101010: the receiver takes its clock from it
  sendByte(0xAB);  // start byte 10101011: the data begins after it
  sendByte(n);
  byte chk = n;
  for (byte i = 0; i < n; i++) {
    sendByte(p[i]);
    chk ^= p[i];
  }
  sendByte(chk);
  digitalWrite(PIN_DATA, LOW);  // back to idle
  digitalWrite(PIN_CLK, LOW);
  setLine(LOW);
}

void setup() {
  Serial.begin(9600);
  pinMode(PIN_DATA, OUTPUT);
  pinMode(PIN_LINE, OUTPUT);
  pinMode(PIN_CLK, OUTPUT);
  pinMode(PIN_RDATA, OUTPUT);
  pinMode(PIN_RCLK, OUTPUT);
  pinMode(PIN_OK, OUTPUT);
  randomSeed(2035);
  Serial.println("Manchester link: TX Tb = 22 ms, RX told Tb = 20 ms");
}

void loop() {
  frameNo++;
  int kind = (frameNo - 1) % 3;
  Serial.print("TX frame ");
  Serial.print(frameNo);
  if (kind == 1) {
    flipAtBit = -1;
    Serial.print(": text \"");
    Serial.print(MSG);
    Serial.println("\"");
    sendFrame((const byte *)MSG, strlen(MSG));
  } else {
    byte test = 0xB2;  // 1 0 1 1 0 0 1 0, the bits of the MATLAB line-code figure
    flipAtBit = (kind == 2) ? 28 : -1;
    Serial.print(": test byte 0xB2 = 10110010");
    if (kind == 2) Serial.print(" + channel error: bit 28 loses its mid-bit transition");
    Serial.println();
    sendFrame(&test, 1);
  }
  Serial.print("   TX sent ");
  Serial.print(nBits);
  Serial.print(" bits | time high: NRZ ");
  Serial.print(50.0 * dataHigh / nBits, 1);
  Serial.print(" %, Manchester ");
  Serial.print(50.0 * lineHigh / nBits, 1);
  Serial.println(" %");
  wait(800);  // quiet line between frames
}
