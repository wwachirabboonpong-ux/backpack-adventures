# 🎒 Overgeared Hero (Roblox) — Developer Onboarding & Handoff Guide

คู่มือฉบับนี้จัดทำขึ้นเพื่อให้โปรแกรมเมอร์, Artist หรือผู้รับช่วงต่อโปรเจกต์สามารถติดตั้งสภาพแวดล้อมการทำงาน (Dev Environment), รันเทสระบบ Multi-Place ในเครื่อง, และเข้าใจกฎเหล็กทางสถาปัตยกรรมของโปรเจกต์ได้ทันที

> 📄 **เอกสารออกแบบหลัก (Single Source of Truth):** ดูรายละเอียด Game Design, UI Layouts, สูตร Combat และ Task Breakdown ทั้งหมดได้ที่ `overgeared_roblox_master_plan_obsidian.md` (**v3.5 — Wiki & Patch-Verified**)

---

## 🛠️ 1. เครื่องมือที่ต้องติดตั้ง (Prerequisites)

โปรเจกต์นี้พัฒนาแบบ **External Editor Workflow (VS Code + Rojo)** เพื่อให้ใช้ Git ทำงานร่วมกันได้สะดวกและแชร์โค้ดระหว่าง 2 Places ได้ 100%

1. **Roblox Studio** (เวอร์ชันล่าสุด)
2. **Visual Studio Code** พร้อม Extensions แนะนำ:
   * `Luau Language Server` (JohnnyMorganz) — Autocomplete & Type Checking (`--!strict`)
   * `Rojo - Roblox Studio Sync` — ซิงก์โค้ดเข้า Studio
   * `StyLua` — จัดฟอร์แมตโค้ดอัตโนมัติ
   * `Selene` — Linter ดักบั๊กและโค้ดที่ไม่ได้มาตรฐาน
3. **Toolchain Manager:** แนะนำ **[Rokit](https://github.com/rojo-rbx/rokit)** (หรือ Aftman) เพื่อคุมเวอร์ชันของเครื่องมือทุกคนในทีมให้ตรงกัน (อ้างอิงไฟล์ `rokit.toml` ในโปรเจกต์):
   * `rojo` (Sync โค้ด)
   * `stylua` (Code Formatter)
   * `selene` (Linter)
   * `lune` (optional: สำหรับรัน Headless `CombatFuzzTester.luau` นอก Studio)
4. **Roblox Studio Plugin:** ติดตั้งปลั๊กอิน **Rojo** ใน Roblox Studio

---

## 🚀 2. เริ่มต้นรันโปรเจกต์ใน 5 นาที (Quick Start)

### ขั้นตอนที่ 1: Clone และติดตั้ง Toolchain
```bash
git clone <repository-url>
cd overgeared-roblox
rokit install
```

### ขั้นตอนที่ 2: รัน Rojo Sync (เลือก Place ที่ต้องการพัฒนา)
โปรเจกต์นี้แยกเป็น **Multi-Place Type B** แต่แชร์โค้ดแกนกลาง (`src/Shared`) ชุดเดียวกัน:

* **พัฒนาฝั่ง Lobby (Meta, Shop, Gear, ProfileStore):**
  ```bash
  rojo serve lobby.project.json
  ```
* **พัฒนาฝั่ง In-Game Sub-Place (Grid, Shop, CombatSimulator):**
  ```bash
  rojo serve subplace.project.json
  ```
จากนั้นเปิดไฟล์ `.rbxl` ของ Place นั้นใน Roblox Studio → กดปุ่ม **Rojo Plugin → Connect**

### ขั้นตอนที่ 3: การเทส Multi-Place ใน Studio (`StudioMockBridge`)
เนื่องจากโหมด Play Solo ใน Roblox Studio ไม่สามารถรัน `TeleportAsync` ข้าม Place จริงได้:
* ระบบมี **`StudioMockBridge.luau`** ที่ตรวจจับ `RunService:IsStudio()` อัตโนมัติ
* เมื่อกด `START` ใน Studio ตัว Bridge จะจำลองการออก `MatchToken`, สร้าง Mock Profile/Build Snapshot และเปิด `Layer_InRun` ขึ้นมาทดสอบได้ทันทีโดยไม่ต้อง Publish ขึ้นเซิร์ฟเวอร์จริง

---

## 📂 3. โครงสร้างโฟลเดอร์โปรเจกต์ (Repository Structure)

```text
overgeared-roblox/
├── README.md                       <-- คู่มือนี้
├── rokit.toml                      <-- ล็อกเวอร์ชัน Rojo, StyLua, Selene
├── stylua.toml                     <-- กฎการจัดฟอร์แมตโค้ด
├── selene.toml                     <-- กฎการตรวจ Linter
├── lobby.project.json              <-- Rojo config สำหรับ Lobby Place
├── subplace.project.json           <-- Rojo config สำหรับ In-Game Sub-Place
├── overgeared_roblox_master_plan_obsidian.md  <-- เอกสารหลัก (อยู่ที่ root ปัจจุบัน; ย้ายเข้า docs/ เมื่อตั้ง Rojo repo)
├── assets/                         <-- ไฟล์ต้นฉบับ Pixel Art (.aseprite / Atlas PNG)
└── src/
    ├── Shared/                     <-- แชร์ทั้ง 2 Places (ReplicatedStorage/Shared)
    │   ├── Configs/                -- Items, Recipes, Heroes, Gear, Pets, Chapters
    │   ├── Engine/                 -- GridMath, SynergySolver, MergeEngine, BoardCompiler, CombatSimulator, EventLogCodec
    │   └── Types/                  -- ItemSchema, CombatTypes, ProfileTypes
    ├── Lobby/                      <-- เฉพาะ Lobby Place
    │   ├── Server/                 -- ProfileManager (ProfileStore), ProfileMigrations, StaminaService, EconomyService, ProcessReceipt
    │   └── Client/                 -- LobbyUIControllers, Shop, Hero/Gear/Pet, TextChatUI
    └── SubPlace/                   <-- เฉพาะ In-Game Sub-Place (Pooled Public Server)
        ├── Server/                 -- RunSessionService, SimulationQueue, ArenaSnapshotHandler, BindToClose
        └── Client/                 -- UILayoutController, BagDragController, InspectorController, BattleReplayer, AudioController
```

---

## ⚠️ 4. กฎเหล็กทางสถาปัตยกรรม (Golden Rules — ห้ามละเมิด!)

เพื่อให้เกมรันลื่น 60 FPS บนมือถือ, คำนวณผลต่อสู้ตรงกัน 100%, และไม่มีช่องโหว่ Rollback ทุกคนในทีมต้องยึดกฎเหล่านี้:

### ⚔️ Deterministic Combat Engine
1. **Integer Ticks Only:** ห้ามใช้เลขทศนิยมบวกเวลา (`t += 0.05`) ใน `CombatSimulator` ให้ใช้จำนวนเต็ม **`1 Tick = 50ms`** (`20 Ticks = 1s`, `ICD = 3 Ticks`, `Round Clock = 600 Ticks / 30s`, `Berserk = 400 Ticks / 10s left`, `Overtime Hard Cap = 1,200 Ticks / 60s`), จำกัด **`Spike` สูงสุด `5` ครั้ง / `40 Ticks`**, และเรียงสูตรดาเมจตาม **Patch 1.34.0** (`AdditionalDMG` บวกก่อน `FinalDmgMult`)
2. **ห้ามใช้ `pairs()` ในลูปต่อสู้เด็ดขาด:** การวนลูปไอเท็มต้องเรียงแบบ **Row-Major (`1..48`)** เท่านั้น เพื่อให้ผล Deterministic 100%
3. **ไม่มี Combat Stamina:** อย่าเพิ่มหลอด Stamina ตอนฟันอาวุธในไฟต์

### 🎨 2D Pixel Art & Mobile Performance (60 FPS)
4. **Pixel Art Settings:** รูป UI ทุกชิ้นต้องตั้ง `ResampleMode = Enum.ResamplerMode.Pixelated`, ใช้ native `16×16` cell art, ล็อก **English-Only (MVP)** pixel font, Virtual **`360×640` (`9:16`)** (Prep `28×28` / Battle `24×24`), และตอนแพ็ก Texture Atlas ต้องทำ **1px Edge Extrude + 2px Padding** เสมอ (ไม่ต้อง Upscale 4x)
5. **Zero Instance Churn:** ห้ามเรียก `Instance.new()` หรือ `:Destroy()` ระหว่างสู้ ให้ดึงจาก Object Pools (`FloatingTextPool`, `ItemFlashPool`, `MergeLinePool`, `GhostCellPool`)
6. **ห้ามใช้ `UIGridLayout` และ `CanvasGroup` บนกระเป๋า/ฉากสู้:** คำนวณตำแหน่ง Grid ตรงด้วย `math.round()` และใช้ Custom Pointer State Machine (`UserInputService`) + `ScreenToVirtual()` แทน `UIDragDetector`
7. **ปิด 3D Avatar:** ทั้ง 2 Places ต้องตั้ง `Players.CharacterAutoLoads = false`

### 🔒 Security, Anti-Rollback & Compliance
8. **Multi-Place Type B:** มีแค่ **Lobby Place** ที่ถือ `ProfileStore:StartSessionAsync()` ส่วน **Sub-Place** เป็น Read-Only และส่งรางวัลกลับด้วย `ProfileStore:MessageAsync()` เท่านั้น
9. **Zero-Trust Client:** Client ส่งได้แค่ Intent ห้ามส่งราคา, ดาเมจ หรือผลแพ้-ชนะ, ห้ามซิงก์ RNG Seed ไปฝั่ง Client, และ Sub-Place ต้องตรวจ **`Snapshot.UserId == player.UserId`** จาก `MemoryStoreService` `MatchToken` เสมอ (ห้ามเชื่อ `TeleportData` ดิบ)
10. **Chat Compliance:** ระบบแชททั้งหมดต้องผูกกับ **`TextChatService`** เท่านั้น ห้ามใช้ `TextService:FilterStringAsync` แบบเก่า

---

## 🧪 5. การทดสอบและ QA ก่อน Merge งาน (Testing Workflow)

1. **รัน Linter & Formatter:**
   ```bash
   stylua --check src/
   selene src/
   ```
2. **รัน Combat Fuzz Tester (ทุกครั้งที่แก้ `src/Shared/Engine/` หรือ `Configs/`):**
   * รัน `CombatFuzzTester.luau` เพื่อจำลองการต่อสู้แบบ Headless **10,000 รอบ** ตรวจสอบว่าไม่มี `NaN`, Infinite Loop, หรือ `buffer` Overflow
3. **Mobile Device Emulation (ทุกครั้งที่แก้ UI):**
   * เปิด Roblox Studio → แท็บ **Test → Device** ทดสอบ Virtual **`360×640` (`9:16`)** บน `iPhone 14/15` (เช็กรอยบาก/Dynamic Island + `ScreenInsets`), `iPad` (เช็ก Pillar Backdrop), และ `1920x1080 PC`
   * ทดสอบ `Touch Lift Offset (+52 Virtual px)` ให้แน่ใจว่านิ้วไม่บังช่อง Socket `◇/◆`

---

## 🔀 6. แนวทาง Git & การส่งต่องาน (Git & Handoff Checklist)

### Branching & Commit Convention
* `main` — โค้ดเสถียรพร้อม Publish เท่านั้น (ห้าม Push ตรง)
* `dev` — กิ่งรวมงานสำหรับทดสอบ
* `feat/<name>`, `fix/<name>`, `balance/<name>` — แตกจาก `dev`
* รูปแบบ Commit: `feat(grid): add 4-way rotation normalization`, `fix(combat): prevent NaN on 0 HP`

### 📋 Handoff Checklist (สำหรับคนส่งมอบงานให้ทีมใหม่)
ก่อนส่งต่อโปรเจกต์ให้ผู้พัฒนาคนถัดไป กรุณาตรวจสอบรายการนี้ให้ครบ:
* [ ] อัปเดตสถานะ Checkbox `[x]` ใน `overgeared_roblox_master_plan_obsidian.md` (v3.5) ให้ตรงกับงานที่ทำเสร็จจริง
* [ ] โอนสิทธิ์เข้าถึง **Roblox Group / Experience** (สิทธิ์ Edit ทั้ง Lobby Place และ In-Game Sub-Place)
* [ ] ตรวจสอบ **Roblox Asset Permissions** (Sprite Atlas, 9-Slice UI, SFX/BGM) ให้อยู่ภายใต้ Group เดียวกัน ไม่ผูกกับบัญชีส่วนตัว
* [ ] ส่งมอบรายการ **Gamepass IDs / DevProduct IDs** และไฟล์ต้นฉบับ `.aseprite` ในโฟลเดอร์ `assets/`
* [ ] แนบข้อมูล `SchemaVersion` ล่าสุดของ `ProfileMigrations.luau` หากมีการแก้โครงสร้าง DataStore