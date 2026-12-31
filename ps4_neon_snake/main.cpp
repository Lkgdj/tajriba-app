#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sstream>
#include <vector>

#include <orbis/libkernel.h>
#include <orbis/Pad.h>
#include <orbis/UserService.h>

#include "/home/antigravity/openorbis/OpenOrbis/PS4Toolchain/samples/_common/graphics.h"
#include "/home/antigravity/openorbis/OpenOrbis/PS4Toolchain/samples/_common/log.h"

// Required by OpenOrbis _common/log.h
std::stringstream debugLogStream;

static const int SCREEN_W = 1920;
static const int SCREEN_H = 1080;
static const int SCREEN_DEPTH = 4;

// Playfield grid centered on 1920x1080
static const int CELL_SIZE = 44;
static const int GRID_W = 36; // 36 * 44 = 1584
static const int GRID_H = 18; // 18 * 44 = 792
static const int BOARD_X = (SCREEN_W - GRID_W * CELL_SIZE) / 2; // 168
static const int BOARD_Y = 152;
static const int BOARD_W = GRID_W * CELL_SIZE;
static const int BOARD_H = GRID_H * CELL_SIZE;

// High score file on PS4
static const char *BEST_SCORE_PATH = "/data/neon_snake_best.bin";

// Simple deterministic PRNG (xorshift32)
static uint32_t g_rng = 0x51A7C0DEu;
static uint32_t rngNext() {
    uint32_t x = g_rng;
    x ^= x << 13;
    x ^= x >> 17;
    x ^= x << 5;
    g_rng = x;
    return x;
}

static inline Color rgb(uint8_t r, uint8_t g, uint8_t b) {
    Color c;
    c.r = r;
    c.g = g;
    c.b = b;
    return c;
}

static inline Color lerpColor(Color a, Color b, float t) {
    if (t < 0.0f) t = 0.0f;
    if (t > 1.0f) t = 1.0f;
    return rgb(
        (uint8_t)(a.r + (b.r - a.r) * t),
        (uint8_t)(a.g + (b.g - a.g) * t),
        (uint8_t)(a.b + (b.b - a.b) * t)
    );
}

// ---------------------------------------------------------------------------
// Themes
// ---------------------------------------------------------------------------

struct Theme {
    const char *name;
    Color bg;
    Color boardBg;
    Color gridLine;
    Color border;
    Color head;
    Color tail;
    Color food;
    Color gold;
    Color text;
    Color muted;
};

static const Theme THEMES[3] = {
    {
        "EMERALD",
        {8, 13, 20},
        {13, 22, 31},
        {19, 34, 46},
        {24, 210, 152},
        {120, 255, 204},
        {14, 118, 110},
        {255, 86, 108},
        {255, 209, 102},
        {244, 248, 252},
        {136, 158, 178},
    },
    {
        "GOLD",
        {12, 10, 16},
        {22, 18, 28},
        {34, 28, 42},
        {255, 198, 72},
        {255, 232, 150},
        {194, 108, 18},
        {46, 213, 146},
        {255, 98, 128},
        {255, 248, 234},
        {176, 162, 144},
    },
    {
        "CYBER",
        {8, 8, 22},
        {14, 14, 34},
        {24, 26, 56},
        {0, 218, 255},
        {150, 248, 255},
        {130, 52, 235},
        {255, 74, 172},
        {255, 228, 92},
        {240, 248, 255},
        {142, 156, 194},
    },
};

// ---------------------------------------------------------------------------
// 5x7 Bitmap Font (compact uppercase + digits + punctuation)
// ---------------------------------------------------------------------------

struct Glyph {
    char ch;
    uint8_t rows[7];
};

static const Glyph FONT[] = {
    {'A', {0x0E,0x11,0x11,0x1F,0x11,0x11,0x11}},
    {'B', {0x1E,0x11,0x11,0x1E,0x11,0x11,0x1E}},
    {'C', {0x0E,0x11,0x10,0x10,0x10,0x11,0x0E}},
    {'D', {0x1C,0x12,0x11,0x11,0x11,0x12,0x1C}},
    {'E', {0x1F,0x10,0x10,0x1E,0x10,0x10,0x1F}},
    {'F', {0x1F,0x10,0x10,0x1E,0x10,0x10,0x10}},
    {'G', {0x0E,0x11,0x10,0x17,0x11,0x11,0x0F}},
    {'H', {0x11,0x11,0x11,0x1F,0x11,0x11,0x11}},
    {'I', {0x0E,0x04,0x04,0x04,0x04,0x04,0x0E}},
    {'J', {0x07,0x02,0x02,0x02,0x12,0x12,0x0C}},
    {'K', {0x11,0x12,0x14,0x18,0x14,0x12,0x11}},
    {'L', {0x10,0x10,0x10,0x10,0x10,0x10,0x1F}},
    {'M', {0x11,0x1B,0x15,0x15,0x11,0x11,0x11}},
    {'N', {0x11,0x19,0x15,0x13,0x11,0x11,0x11}},
    {'O', {0x0E,0x11,0x11,0x11,0x11,0x11,0x0E}},
    {'P', {0x1E,0x11,0x11,0x1E,0x10,0x10,0x10}},
    {'Q', {0x0E,0x11,0x11,0x11,0x15,0x12,0x0D}},
    {'R', {0x1E,0x11,0x11,0x1E,0x14,0x12,0x11}},
    {'S', {0x0F,0x10,0x10,0x0E,0x01,0x01,0x1E}},
    {'T', {0x1F,0x04,0x04,0x04,0x04,0x04,0x04}},
    {'U', {0x11,0x11,0x11,0x11,0x11,0x11,0x0E}},
    {'V', {0x11,0x11,0x11,0x11,0x11,0x0A,0x04}},
    {'W', {0x11,0x11,0x11,0x15,0x15,0x1B,0x11}},
    {'X', {0x11,0x11,0x0A,0x04,0x0A,0x11,0x11}},
    {'Y', {0x11,0x11,0x0A,0x04,0x04,0x04,0x04}},
    {'Z', {0x1F,0x01,0x02,0x04,0x08,0x10,0x1F}},
    {'0', {0x0E,0x11,0x13,0x15,0x19,0x11,0x0E}},
    {'1', {0x04,0x0C,0x04,0x04,0x04,0x04,0x0E}},
    {'2', {0x0E,0x11,0x01,0x02,0x04,0x08,0x1F}},
    {'3', {0x1F,0x02,0x04,0x02,0x01,0x11,0x0E}},
    {'4', {0x02,0x06,0x0A,0x12,0x1F,0x02,0x02}},
    {'5', {0x1F,0x10,0x1E,0x01,0x01,0x11,0x0E}},
    {'6', {0x06,0x08,0x10,0x1E,0x11,0x11,0x0E}},
    {'7', {0x1F,0x01,0x02,0x04,0x08,0x08,0x08}},
    {'8', {0x0E,0x11,0x11,0x0E,0x11,0x11,0x0E}},
    {'9', {0x0E,0x11,0x11,0x0F,0x01,0x02,0x0C}},
    {':', {0x00,0x04,0x04,0x00,0x04,0x04,0x00}},
    {'/', {0x01,0x01,0x02,0x04,0x08,0x10,0x10}},
    {'-', {0x00,0x00,0x00,0x1F,0x00,0x00,0x00}},
    {'+', {0x00,0x04,0x04,0x1F,0x04,0x04,0x00}},
    {'.', {0x00,0x00,0x00,0x00,0x00,0x0C,0x0C}},
    {'!', {0x04,0x04,0x04,0x04,0x04,0x00,0x04}},
    {' ', {0x00,0x00,0x00,0x00,0x00,0x00,0x00}},
};

static const uint8_t *findGlyph(char c) {
    if (c >= 'a' && c <= 'z') c = (char)(c - 'a' + 'A');
    const int n = (int)(sizeof(FONT) / sizeof(FONT[0]));
    for (int i = 0; i < n; i++) {
        if (FONT[i].ch == c) return FONT[i].rows;
    }
    return NULL;
}

static int textWidth(const char *s, int scale) {
    if (!s || !*s) return 0;
    return (int)strlen(s) * (6 * scale) - scale;
}

static void drawRectSafe(Scene2D *scene, int x, int y, int w, int h, Color c) {
    if (x < 0) { w += x; x = 0; }
    if (y < 0) { h += y; y = 0; }
    if (x + w > SCREEN_W) w = SCREEN_W - x;
    if (y + h > SCREEN_H) h = SCREEN_H - y;
    if (w <= 0 || h <= 0) return;
    scene->DrawRectangle(x, y, w, h, c);
}

static void drawText(Scene2D *scene, const char *s, int x, int y, int scale, Color c) {
    int cx = x;
    while (*s) {
        const uint8_t *rows = findGlyph(*s);
        if (rows) {
            for (int r = 0; r < 7; r++) {
                uint8_t bits = rows[r];
                for (int col = 0; col < 5; col++) {
                    if (bits & (1 << (4 - col))) {
                        drawRectSafe(scene, cx + col * scale, y + r * scale, scale, scale, c);
                    }
                }
            }
        }
        cx += 6 * scale;
        s++;
    }
}

static void drawTextCentered(Scene2D *scene, const char *s, int centerX, int y, int scale, Color c) {
    int w = textWidth(s, scale);
    drawText(scene, s, centerX - w / 2, y, scale, c);
}

static void drawFrameBorder(Scene2D *scene, int x, int y, int w, int h, int thick, Color c) {
    drawRectSafe(scene, x, y, w, thick, c);
    drawRectSafe(scene, x, y + h - thick, w, thick, c);
    drawRectSafe(scene, x, y, thick, h, c);
    drawRectSafe(scene, x + w - thick, y, thick, h, c);
}

// ---------------------------------------------------------------------------
// High Score Persistence
// ---------------------------------------------------------------------------

static int loadBestScore() {
    FILE *f = fopen(BEST_SCORE_PATH, "rb");
    if (!f) return 0;
    int v = 0;
    fread(&v, sizeof(v), 1, f);
    fclose(f);
    if (v < 0 || v > 99999) return 0;
    return v;
}

static void saveBestScore(int v) {
    FILE *f = fopen(BEST_SCORE_PATH, "wb");
    if (!f) return;
    fwrite(&v, sizeof(v), 1, f);
    fclose(f);
}

// ---------------------------------------------------------------------------
// Game State
// ---------------------------------------------------------------------------

struct Pt { int x; int y; };

enum Dir { DIR_UP = 0, DIR_RIGHT = 1, DIR_DOWN = 2, DIR_LEFT = 3 };
enum Mode { MODE_TITLE = 0, MODE_PLAY = 1, MODE_PAUSE = 2, MODE_OVER = 3 };

struct Game {
    Mode mode;
    std::vector<Pt> snake;
    Dir dir;
    Dir nextDir;
    Pt food;
    bool foodIsGold;
    int applesEaten;
    int score;
    int best;
    int speedIdx;   // 0=SLOW, 1=NORMAL, 2=TURBO
    bool wrapWalls; // true=WRAP, false=SOLID
    int themeIdx;   // 0..2
    int tickFrames;
    int frameCount;
    int flashFrames;
    Color flashColor;
    int vibeFrames;
};

static const int SPEED_FRAMES[3] = {10, 6, 4};
static const char *SPEED_NAMES[3] = {"SLOW", "NORMAL", "TURBO"};

static bool occupies(const Game &g, int x, int y) {
    for (size_t i = 0; i < g.snake.size(); i++) {
        if (g.snake[i].x == x && g.snake[i].y == y) return true;
    }
    return false;
}

static void spawnFood(Game &g) {
    for (int tries = 0; tries < 200; tries++) {
        int fx = (int)(rngNext() % (uint32_t)GRID_W);
        int fy = (int)(rngNext() % (uint32_t)GRID_H);
        if (!occupies(g, fx, fy)) {
            g.food = {fx, fy};
            g.foodIsGold = (g.applesEaten > 0 && (g.applesEaten % 5 == 0));
            return;
        }
    }
    g.food = {0, 0};
    g.foodIsGold = false;
}

static void resetMatch(Game &g) {
    g.snake.clear();
    int cx = GRID_W / 2;
    int cy = GRID_H / 2;
    for (int i = 0; i < 5; i++) {
        g.snake.push_back({cx - i, cy});
    }
    g.dir = DIR_RIGHT;
    g.nextDir = DIR_RIGHT;
    g.score = 0;
    g.applesEaten = 0;
    g.tickFrames = 0;
    g.flashFrames = 0;
    spawnFood(g);
}

static void applyLightbar(int pad, const Theme &t, bool danger) {
    if (pad < 0) return;
    OrbisPadColor c;
    if (danger) {
        c = {255, 40, 60, 255};
    } else {
        c = {t.border.r, t.border.g, t.border.b, 255};
    }
    scePadSetLightBar(pad, &c);
}

static void triggerVibe(int pad, uint8_t lg, uint8_t sm) {
    if (pad < 0) return;
    OrbisPadVibeParam v;
    v.lgMotor = lg;
    v.smMotor = sm;
    scePadSetVibration(pad, &v);
}

static void stepSnake(Game &g, int pad) {
    const Theme &t = THEMES[g.themeIdx];
    g.dir = g.nextDir;
    Pt head = g.snake[0];
    if (g.dir == DIR_UP) head.y--;
    else if (g.dir == DIR_DOWN) head.y++;
    else if (g.dir == DIR_LEFT) head.x--;
    else head.x++;

    if (g.wrapWalls) {
        if (head.x < 0) head.x = GRID_W - 1;
        if (head.x >= GRID_W) head.x = 0;
        if (head.y < 0) head.y = GRID_H - 1;
        if (head.y >= GRID_H) head.y = 0;
    } else {
        if (head.x < 0 || head.x >= GRID_W || head.y < 0 || head.y >= GRID_H) {
            g.mode = MODE_OVER;
            g.flashFrames = 18;
            g.flashColor = rgb(255, 64, 80);
            g.vibeFrames = 16;
            applyLightbar(pad, t, true);
            triggerVibe(pad, 200, 180);
            return;
        }
    }

    // Check self-collision (ignore tail since it moves unless eating)
    bool eating = (head.x == g.food.x && head.y == g.food.y);
    size_t checkCount = eating ? g.snake.size() : (g.snake.size() - 1);
    for (size_t i = 0; i < checkCount; i++) {
        if (g.snake[i].x == head.x && g.snake[i].y == head.y) {
            g.mode = MODE_OVER;
            g.flashFrames = 18;
            g.flashColor = rgb(255, 64, 80);
            g.vibeFrames = 16;
            applyLightbar(pad, t, true);
            triggerVibe(pad, 200, 180);
            return;
        }
    }

    g.snake.insert(g.snake.begin(), head);
    if (eating) {
        int pts = g.foodIsGold ? 3 : 1;
        g.score += pts;
        g.applesEaten += 1;
        if (g.score > g.best) {
            g.best = g.score;
            saveBestScore(g.best);
        }
        g.flashFrames = 8;
        g.flashColor = g.foodIsGold ? t.gold : t.border;
        g.vibeFrames = g.foodIsGold ? 10 : 5;
        triggerVibe(pad, g.foodIsGold ? 140 : 70, g.foodIsGold ? 120 : 40);
        spawnFood(g);
    } else {
        g.snake.pop_back();
    }
}

// ---------------------------------------------------------------------------
// Rendering
// ---------------------------------------------------------------------------

static void render(Scene2D *scene, const Game &g) {
    const Theme &t = THEMES[g.themeIdx];

    // Clear background
    scene->FrameBufferFill(t.bg);

    // Subtle animated ambient sparkles in outer frame
    for (int i = 0; i < 24; i++) {
        int sx = (i * 197 + g.frameCount * ((i % 3) + 1) / 3) % SCREEN_W;
        int sy = (i * 131 + (i % 5) * 43) % SCREEN_H;
        if (sx >= BOARD_X - 8 && sx <= BOARD_X + BOARD_W + 8 &&
            sy >= BOARD_Y - 8 && sy <= BOARD_Y + BOARD_H + 8) {
            continue;
        }
        drawRectSafe(scene, sx, sy, 4, 4, lerpColor(t.bg, t.border, 0.35f));
    }

    // Top HUD Header
    drawText(scene, "NEON SNAKE PS4", BOARD_X, 46, 6, t.border);
    drawText(scene, "HOMEBREW EDITION", BOARD_X + 2, 102, 3, t.muted);

    char buf[64];
    snprintf(buf, sizeof(buf), "SCORE: %03d", g.score);
    drawText(scene, buf, BOARD_X + 690, 56, 4, t.text);

    snprintf(buf, sizeof(buf), "BEST: %03d", g.best);
    drawText(scene, buf, BOARD_X + 980, 56, 4, t.gold);

    snprintf(buf, sizeof(buf), "SPEED: %s", SPEED_NAMES[g.speedIdx]);
    drawText(scene, buf, BOARD_X + 690, 98, 3, t.muted);

    snprintf(buf, sizeof(buf), "WALLS: %s", g.wrapWalls ? "WRAP" : "SOLID");
    drawText(scene, buf, BOARD_X + 980, 98, 3, t.muted);

    snprintf(buf, sizeof(buf), "THEME: %s", t.name);
    drawText(scene, buf, BOARD_X + 1270, 98, 3, t.border);

    // Playfield background + subtle grid
    drawRectSafe(scene, BOARD_X, BOARD_Y, BOARD_W, BOARD_H, t.boardBg);
    for (int gx = 1; gx < GRID_W; gx++) {
        drawRectSafe(scene, BOARD_X + gx * CELL_SIZE, BOARD_Y, 1, BOARD_H, t.gridLine);
    }
    for (int gy = 1; gy < GRID_H; gy++) {
        drawRectSafe(scene, BOARD_X, BOARD_Y + gy * CELL_SIZE, BOARD_W, 1, t.gridLine);
    }

    // Outer neon border (flashes when eating or crashing)
    Color borderCol = (g.flashFrames > 0) ? lerpColor(t.border, g.flashColor, 0.85f) : t.border;
    drawFrameBorder(scene, BOARD_X - 6, BOARD_Y - 6, BOARD_W + 12, BOARD_H + 12, 6, borderCol);
    if (g.flashFrames > 0) {
        drawFrameBorder(scene, BOARD_X - 12, BOARD_Y - 12, BOARD_W + 24, BOARD_H + 24, 4,
                        lerpColor(t.bg, g.flashColor, 0.45f));
    }

    // Draw Food (pulsing neon orb)
    int pulse = ((g.frameCount / 6) % 4);
    if (pulse == 3) pulse = 1;
    int fpad = 5 + pulse * 2;
    Color fc = g.foodIsGold ? t.gold : t.food;
    int fx = BOARD_X + g.food.x * CELL_SIZE;
    int fy = BOARD_Y + g.food.y * CELL_SIZE;
    drawRectSafe(scene, fx + fpad - 3, fy + fpad - 3, CELL_SIZE - (fpad - 3) * 2, CELL_SIZE - (fpad - 3) * 2,
                 lerpColor(t.boardBg, fc, 0.35f));
    drawRectSafe(scene, fx + fpad, fy + fpad, CELL_SIZE - fpad * 2, CELL_SIZE - fpad * 2, fc);
    drawRectSafe(scene, fx + fpad + 6, fy + fpad + 6, 8, 8, rgb(255, 255, 255));

    // Draw Snake
    int len = (int)g.snake.size();
    for (int i = len - 1; i >= 0; i--) {
        float ratio = (len <= 1) ? 0.0f : (float)i / (float)(len - 1);
        Color segCol = lerpColor(t.head, t.tail, ratio);
        int pad = (i == 0) ? 2 : 4;
        int sx = BOARD_X + g.snake[i].x * CELL_SIZE + pad;
        int sy = BOARD_Y + g.snake[i].y * CELL_SIZE + pad;
        int sz = CELL_SIZE - pad * 2;
        drawRectSafe(scene, sx, sy, sz, sz, segCol);

        // Eyes on head facing movement direction
        if (i == 0) {
            Color eye = rgb(8, 12, 18);
            int ex1 = sx + 8, ey1 = sy + 8, ex2 = sx + sz - 15, ey2 = sy + 8;
            if (g.dir == DIR_DOWN) { ey1 = ey2 = sy + sz - 15; }
            else if (g.dir == DIR_LEFT) { ex1 = ex2 = sx + 8; ey1 = sy + 8; ey2 = sy + sz - 15; }
            else if (g.dir == DIR_RIGHT) { ex1 = ex2 = sx + sz - 15; ey1 = sy + 8; ey2 = sy + sz - 15; }
            drawRectSafe(scene, ex1, ey1, 7, 7, eye);
            drawRectSafe(scene, ex2, ey2, 7, 7, eye);
        }
    }

    // Center Overlays for Title / Pause / Game Over
    int centerX = BOARD_X + BOARD_W / 2;
    int centerY = BOARD_Y + BOARD_H / 2;

    if (g.mode == MODE_TITLE) {
        drawRectSafe(scene, centerX - 390, centerY - 170, 780, 340, rgb(10, 16, 26));
        drawFrameBorder(scene, centerX - 390, centerY - 170, 780, 340, 5, t.border);
        drawTextCentered(scene, "NEON SNAKE PS4", centerX, centerY - 110, 7, t.border);
        drawTextCentered(scene, "GOLD STAR APPLE = +3 PTS", centerX, centerY - 22, 3, t.gold);
        if ((g.frameCount / 22) % 2 == 0) {
            drawTextCentered(scene, "PRESS X TO START", centerX, centerY + 54, 5, t.text);
        }
        drawTextCentered(scene, "TRI: SPEED   CIR: WALLS   SQ: THEME", centerX, centerY + 122, 3, t.muted);
    } else if (g.mode == MODE_PAUSE) {
        drawRectSafe(scene, centerX - 280, centerY - 110, 560, 220, rgb(10, 16, 26));
        drawFrameBorder(scene, centerX - 280, centerY - 110, 560, 220, 5, t.gold);
        drawTextCentered(scene, "PAUSED", centerX, centerY - 56, 8, t.gold);
        drawTextCentered(scene, "OPTIONS: RESUME   X: RESTART", centerX, centerY + 42, 3, t.text);
    } else if (g.mode == MODE_OVER) {
        drawRectSafe(scene, centerX - 360, centerY - 165, 720, 330, rgb(18, 10, 16));
        drawFrameBorder(scene, centerX - 360, centerY - 165, 720, 330, 5, rgb(255, 86, 108));
        drawTextCentered(scene, "GAME OVER", centerX, centerY - 108, 8, rgb(255, 86, 108));
        snprintf(buf, sizeof(buf), "SCORE: %d   BEST: %d", g.score, g.best);
        drawTextCentered(scene, buf, centerX, centerY - 12, 4, t.gold);
        if ((g.frameCount / 20) % 2 == 0) {
            drawTextCentered(scene, "PRESS X TO PLAY AGAIN", centerX, centerY + 72, 4, t.text);
        }
    }

    // Bottom hint bar
    drawTextCentered(
        scene,
        "DPAD/STICK: MOVE   X: START   OPTIONS: PAUSE   TRI: SPEED   CIR: WALLS   SQ: THEME",
        SCREEN_W / 2,
        992,
        3,
        t.muted
    );
}

// ---------------------------------------------------------------------------
// Entry Point
// ---------------------------------------------------------------------------

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);

    auto *scene = new Scene2D(SCREEN_W, SCREEN_H, SCREEN_DEPTH);
    if (!scene->Init(0xC000000, 2)) {
        for (;;) {}
    }

    // Initialize DualShock 4 pad
    int pad = -1;
    int userId = 0;
    if (scePadInit() == 0) {
        OrbisUserServiceInitializeParams param;
        param.priority = ORBIS_KERNEL_PRIO_FIFO_LOWEST;
        sceUserServiceInitialize(&param);
        sceUserServiceGetInitialUser(&userId);
        pad = scePadOpen(userId, 0, 0, NULL);
    }

    Game g;
    g.mode = MODE_TITLE;
    g.speedIdx = 1;
    g.wrapWalls = true;
    g.themeIdx = 0;
    g.frameCount = 0;
    g.flashFrames = 0;
    g.vibeFrames = 0;
    g.best = loadBestScore();
    resetMatch(g);
    applyLightbar(pad, THEMES[g.themeIdx], false);

    uint32_t prevButtons = 0;
    int frameID = 0;

    for (;;) {
        OrbisPadData padData;
        memset(&padData, 0, sizeof(padData));
        if (pad >= 0) {
            scePadReadState(pad, &padData);
        }

        uint32_t btn = padData.buttons;
        uint32_t pressed = btn & ~prevButtons;
        prevButtons = btn;

        // Global option toggles
        if (pressed & ORBIS_PAD_BUTTON_TRIANGLE) {
            g.speedIdx = (g.speedIdx + 1) % 3;
        }
        if (pressed & ORBIS_PAD_BUTTON_CIRCLE) {
            g.wrapWalls = !g.wrapWalls;
        }
        if (pressed & ORBIS_PAD_BUTTON_SQUARE) {
            g.themeIdx = (g.themeIdx + 1) % 3;
            applyLightbar(pad, THEMES[g.themeIdx], g.mode == MODE_OVER);
        }

        // Start / Restart / Pause
        if (g.mode == MODE_TITLE || g.mode == MODE_OVER) {
            if (pressed & ORBIS_PAD_BUTTON_CROSS) {
                resetMatch(g);
                g.mode = MODE_PLAY;
                applyLightbar(pad, THEMES[g.themeIdx], false);
            }
        } else if (g.mode == MODE_PAUSE) {
            if (pressed & ORBIS_PAD_BUTTON_OPTIONS) {
                g.mode = MODE_PLAY;
            } else if (pressed & ORBIS_PAD_BUTTON_CROSS) {
                resetMatch(g);
                g.mode = MODE_PLAY;
                applyLightbar(pad, THEMES[g.themeIdx], false);
            }
        } else if (g.mode == MODE_PLAY) {
            if (pressed & ORBIS_PAD_BUTTON_OPTIONS) {
                g.mode = MODE_PAUSE;
            }

            // Direction from D-pad or left stick
            bool up = (btn & ORBIS_PAD_BUTTON_UP) || (padData.leftStick.y < 64);
            bool down = (btn & ORBIS_PAD_BUTTON_DOWN) || (padData.leftStick.y > 192);
            bool left = (btn & ORBIS_PAD_BUTTON_LEFT) || (padData.leftStick.x < 64);
            bool right = (btn & ORBIS_PAD_BUTTON_RIGHT) || (padData.leftStick.x > 192);

            if (up && g.dir != DIR_DOWN) g.nextDir = DIR_UP;
            else if (down && g.dir != DIR_UP) g.nextDir = DIR_DOWN;
            else if (left && g.dir != DIR_RIGHT) g.nextDir = DIR_LEFT;
            else if (right && g.dir != DIR_LEFT) g.nextDir = DIR_RIGHT;

            g.tickFrames++;
            if (g.tickFrames >= SPEED_FRAMES[g.speedIdx]) {
                g.tickFrames = 0;
                stepSnake(g, pad);
            }
        }

        // Handle feedback timers
        if (g.flashFrames > 0) g.flashFrames--;
        if (g.vibeFrames > 0) {
            g.vibeFrames--;
            if (g.vibeFrames == 0) {
                triggerVibe(pad, 0, 0);
            }
        }

        g.frameCount++;

        render(scene, g);

        scene->SubmitFlip(frameID);
        scene->FrameWait(frameID);
        scene->FrameBufferSwap();
        frameID++;
    }

    return 0;
}
