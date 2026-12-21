---
title: Overgeared Hero Roblox - Complete Master Plan (Single Source of Truth)
version: v3.5 (Wiki & Patch-Verified, Production-Ready)
status: planning
engine: Roblox Studio (Luau / 2026)
language: English-Only (MVP)
tags:
  - project/overgeared-roblox
  - gdd
  - tdd
  - roadmap
  - architecture
  - moc
created: 2026-12-19
updated: 2026-12-20
---

# 🎒 Overgeared Hero (Roblox) — Complete Master Plan (v3.5)

> [!info] Scope & Golden Constraints (v3.5)
> - **Language & Platform (MVP):** ล็อกเป็น **English-Only** (ใช้ Pixel Font อังกฤษคมชัด 100%) และรองรับ **Mobile / Tablet / PC** (ปิด Console ช่วง MVP)
> - **Visuals:** 2D Pixel Art แท้ (`Enum.ResamplerMode.Pixelated`, 1px Edge Extrude + 2px Padding, `math.round()` พิกัดลงล็อก, Virtual $360 \times 640$ (`9:16`) + Pillar Backdrop + `ScreenInsets` หลบรอยบาก, `Players.CharacterAutoLoads = false`)
> - **Backpack & Merge:** ทำ Pixel Art แยกตามขนาดกระเป๋า 3 ระดับ (`Base 24` / `Rare 36` / `Legendary 48` ช่อง) + **Free-Form Side Storage** (พื้นที่พักของลายทแยง ไม่มีเส้นตาราง วางพักได้ทุกทรง เก็บข้ามรอบได้แต่ไม่ทำงานในไฟต์), **Deferred Orthogonal Merge** (4 ทิศ ห้ามเฉียง + Explicit Pair Locking + Overflow Queue), Dual-Bag Live Battle, **ไม่มี Combat Stamina**
> - **Combat Engine:** Server-Authoritative แบบ **Integer Tick ล้วน 100%** ($1\text{ Tick} = 50\text{ms}$), ห้ามใช้ `pairs()`, Dynamic `buffer`, และ `CombatFuzzTester` 10,000 รอบ
> - **Server Architecture (Type B):** แยก **Lobby Place (Full Write Authority)** กับ **In-Game Sub-Place (Pooled Public Server 15–25 คน/ห้อง + Read-Only Snapshot + `MessageAsync` Ledger)** ส่งข้อมูลข้าม Place ด้วย `MemoryStoreService` `MatchToken`
> - **Monetization:** ตัดระบบดูโฆษณาและปุ่ม `+1G` ออกทั้งหมด เปลี่ยนช่องทางเสริม/โควตาเพิ่มเป็น **Robux** (Gamepasses + DevProducts) และแสดง `% Drop Rate` ทศนิยมชัดเจนทุกตู้สุ่ม
> - **Exclusions (ตัดออกตามแผน):** ❌ ไม่ทำระบบ **Showcase** (S-Gear) และ ❌ ไม่ทำ **Clan Raid**

---

## 1. งานภาพ 2D Pixel Art, ระบบสี, Typography และ Button System `[MVP]`

### 1.1 Native Pixel Art & Framing
* **Pixelated Resampling:** ตั้งค่า `ResampleMode = Enum.ResamplerMode.Pixelated` บน `ImageLabel` และ `ImageButton` ทุกชิ้น อัปโหลดไฟล์ขนาดพิกเซลจริง **ไม่ต้อง Upscale 4x** (Engine เก็บแบบ Uncompressed ประหยัด VRAM มากกว่า 30 เท่า)
* **Texture Atlas Standard:** แพ็กไอคอนลงชีต $512 \times 512$ หรือ $1024 \times 1024$ โดยทำ **1px Edge Extrude** (ยืดสีขอบนอกสุด 1px) + **2px Padding** รอบทุกเฟรม ป้องกันขอบใสแหว่งและ Sub-pixel Shimmering
* **Virtual Resolution & Pillar Framing:** คุมพื้นที่คอนเทนต์หลักในสัดส่วนแนวตั้ง **`360×640 px`** ($9:16$, ตรงกับพื้นที่จริง `~9:16.3` ระหว่างเสาหิน) กลางจอด้วย `UIAspectRatioConstraint` + `UIScale` (ใช้ Fractional Scale บนมือถือเพื่อให้เต็มจอมากที่สุด คู่กับ `math.round()` พิกัด Virtual + 1px Edge Extrude + 2px Padding กันขอบเบี้ยว; มีตัวเลือก Integer Snap สำหรับ Desktop/Pillarbox) และตั้ง `ScreenGui.ScreenInsets` หลบรอยบาก/แถบโฮมมือถือ ส่วนพื้นที่เกินซ้าย-ขวาบน PC/Tablet ถมด้วย **Tileable Stone Pillar Backdrop**
* **Grid Cell Unit (เทียบจากต้นฉบับ `16×16` native px, ไอเท็ม `15×15` ในเส้นตาราง `1px`, ชีต $8\times6$ ขนาด `129×97` px):**
  * **In-Run Prep (`HeroBagPanel`):** `1 Cell = 28×28 px` (Virtual) → กว้าง `8×28 (224) + gap (8) + 2×28 (56) + frame (16) = 304 / 360 px` | สูง `Lid+Pets (46) + 6×28 (168) + bottom (10) = 224 px` (`35.0%` ของ `640 px`)
  * **In-Run Battle (`HeroBagPanel` & `EnemyBagPanel`):** ย่อลงเหลือ `1 Cell = 24×24 px` (สอดคล้องกับเกมต้นฉบับที่ย่อกระเป๋า ~10–14% ตอนสู้):
    * `HeroBagPanel (8×6 + 2×6)`: กว้าง `262 / 360 px` (`8×24 + 6 + 2×24 + 16`) | สูง `Lid+Pets (44) + 6×24 (144) + bottom (12) = 200 px` (`31.3%` ของ `640 px`)
    * `EnemyBagPanel (6×5)`: กว้าง `208 / 360 px` (`6×24 + 48 + 16`) | สูง `5×24 (120) + frame (24) = 144 px` (`22.5%` ของ `640 px`)
  * รองรับรูปทรง $1\times1$, $1\times2$, $2\times1$, $1\times3$, $1\times4$, $2\times2$, $2\times3$, รูปตัว `L`, และรูปตัว `T` ($3\times3$)

### 1.2 Dark Arcane Pixel Palette
* **พื้นหลังและเส้นขอบ:** พื้นลึก `#120E1D` | พื้นโมดอล/ช่องตาราง `#1B162C` | เส้นตาราง `#2A2342` | เส้นตัดขอบพิกเซล `#09070F` (`1–2 px`)
* **Rarity Tokens:** `Common` `#94A3B8` | `Uncommon` `#22C55E` | `Rare` `#38BDF8` | `Epic` `#C026D3` | `Legendary` `#F59E0B` | `Mythic` `#F43F5E`

### 1.3 Typography 5 ระดับ (`RichText = true`, English Pixel Font)
| ระดับ | ขนาดอ้างอิง (Virtual `360×640`) | Stroke / สไตล์ | การใช้งาน |
| :--- | :---: | :--- | :--- |
| **L1 Title** | `16–18 px` (Bold) | `#09070F` `2 px` | ริบบิ้นชื่อ 2 ชั้น, ชื่อด่าน, `VICTORY` |
| **L2 Header** | `12–14 px` (Bold) | `#09070F` `1.5 px` | ชื่อไอเท็ม/ฮีโร่, สกุลเงิน |
| **L3 Telemetry** | `10–11 px` (Tabular) | `#09070F` `1 px` | `49.0K`, `8958`, `1.9s`, `85%`, `29:68` |
| **L4 Body** | `9–10 px` (Regular) | ไม่มี Stroke (พื้นลายเส้นทแยง) | คำอธิบายสกิล, Inline Glossary |
| **L5 Micro Badge** | `8 px` (Bold) | `#09070F` `1 px` | `SALE`, `NEW`, `S`, `LV.21`, `Tier.5` |

* **กฎการแสดงตัวเลข:** น้อยกว่า `10,000` แสดงครบไม่มีลูกน้ำ (`8958`, `5239`); ตั้งแต่ `10,000` ขึ้นไปย่อทศนิยม 1 ตำแหน่ง (`12.9K`, `49.0K`, `498.3K`) นำหน้าด้วย Micro-Icon `10×10 px` เสมอ; ไฮไลต์ตัวเลขสกิลสีเหลืองทอง, ชื่อสแตกในวงเล็บเหลี่ยมสีม่วงอ่อน (`[Charge]`, `[Bleed]`), Socket สีเหลือง (`◆`), ค่าบัฟสดสีเขียว (`#4ADE80`)

### 1.4 Button Taxonomy (9-Slice `24×24`, `SliceCenter = Rect.new(6,6,18,18)`)
* **Slanted Trapezoid:** ปุ่ม `CLAN`, `START`, `Enter Arena` หน้า Lobby (ขอบคู่ + ลายจุดพิกเซล)
* **Double-Border Rectangles:** ปุ่ม Action (`EQUIP`, `MERGE`, `START BATTLE`) มีฐานนูนล่าง `3 px` กดแล้วหดฐานและดันข้อความลง `Y+2 px`
* **Pop-out Icon Buttons:** ปุ่ม `BLESSING` และแท็บ Bottom Nav ที่ถูกเลือก
* **Diamond Close (`X`):** ปุ่มข้าวหลามตัดสีแดงวางทับขอบล่างกึ่งกลางทุก Modal
* **Mobile Hitbox & States:** ขั้นต่ำ `44×44 pt`, ครบ 5 สถานะ (`Default`, `Hover`, `Pressed`, `Disabled`, `Red Dot / Cost Chip`)

---

## 2. ผัง UI Layout ครบทุกหน้าจอ (8 Screens + 6 Overlay Modals)

### แถบนำทางหลักด้านล่าง (Bottom Navigation — 5 แท็บเท่ากัน)
1. **Shop** (หีบ) | 2. **ITEM** (กระเป๋า — `HERO` / `GEAR` / `PET` + `2 Presets`) | 3. **ADVENTURE** (ประตูมิติ — หน้าหลัก) | 4. **PROGRESSION** (หนังสือ — `TRAINING` / `ARTIFACT`) | 5. **Dungeon / Modes** (ประตูเหล็ก)

### ตารางสัดส่วนหน้าจอหลักทั้ง 8 หน้า
| หน้าจอ (Phase) | โซนบน (Top) | โซนกลาง (Main Stage / Content) | โซนล่าง (Controls / Dock) |
| :--- | :--- | :--- | :--- |
| **1. Adventure (Lobby)** `[Meta Core]` | `12%`: ซ้าย Profile + Title + CP, ขวา Energy (`⚡50/50`) + Gems + Menu `≡` | `56%`: ชื่อด่าน + `Best Round` + CP แนะนำ, ซ้าย 3 ปุ่ม (`PRIVILEGE/FUND/PASS`), ขวา 6 ปุ่ม (`QUEST/RANKINGS/RUSH/EVENTS/ENDLESS TOWER`), กลางเกาะ 2D ฮีโร่+สัตว์เลี้ยง+หีบ + 3 ปุ่ม (`CHAPTER BREAKTHROUGH / EXPEDITION / STAR CHALLENGE`) | `32%`: แถวปุ่มคางหมู `CLAN` + `START (⚡5)` + `Enter Arena` → แถบแชทเซิร์ฟเวอร์ (**`TextChatService`**) → Bottom Nav 5 แท็บ |
| **2. Stage Prep (Pre-Run)** `[Meta Core]` | `10%`: `Best Round`, ชื่อด่าน, Energy, **Stage Modifier Icons** 2 ช่อง | **แท็บ Hero/Gear (`38%`):** ซ้ายฮีโร่+CP vs ขวา **Node Map 12 Round** + ธง Best Round + บอส+Gimmick (แท็บ Gear ซ้อนช่อง Gear $3\times2$)<br>**แท็บ Pet/Supplies (`60%`):** ย่อ Stage เพื่อกางกระเป๋า, การ์ด `BACKPACK`, Pet 3 ช่อง, เกจ `Supply Ability` | ลิ้นชัก 4 แท็บ (`Hero` / `Gear` / `Pet` / `Supplies` แบ่งกล่องตามราคา `2`, `3` ด้วยทรง Grid จริง) → Footer (`←`, `START ⚡5`, `1 Preset ▸`) |
| **3. ITEM (`HERO`/`GEAR`/`PET`)** `[Meta Core]` | `6%`: ซ้าย `1 Preset ▸ ✎` (2 ช่อง), ขวา `Gems` | **`HERO`:** กริด 4 คอลัมน์แบ่ง 3 คลาส<br>**`GEAR`:** แท่นฮีโร่ล้อม 6 ช่อง (`1 Weapon`, `1 Shield`, `2 Rings`, `2 Gloves` + `Slot LV.XX`) + `HP/ATK/Initial Block` + `MERGE` + `Disassembly/Craft` (Ch.50+) → คลัง 5 คอลัมน์ (Virtualized)<br>**`PET`:** แท่น 3 ช่อง (ช่อง 3 ล็อก) + 3 ค่าพลัง → คลัง 4 คอลัมน์ | `16%`: Sub-Tab `HERO / GEAR / PET` ซ้อนบน Bottom Nav 5 แท็บ |
| **4. PROGRESSION (`TRAINING`/`ARTIFACT`)** `[Meta Core / Post-Launch]` | `6%`: ขวาแสดง `Coins` หรือ `Holy Fire / Gems` | **`TRAINING` (`52%`):** เส้นไต่ระดับแนวตั้ง (ตัน `LV.1500`), หมุดเลื่อนยศทุก 30 ขั้น, หีบเหรียญ<br>**`ARTIFACT` `[Post-Launch]`:** แท่น `Pray` (1x/5x + Pity 50) + คลัง Artifact (`★0–10`) + `Restore` | **`TRAINING` (`42%`):** 3 ค่าพลัง → การ์ดอัป 3 ช่อง (`HP` / `ATK` / `INITIAL BLOCK` มี Tier-Lock `MAX`) → Sub-Tab `TRAINING / ARTIFACT` → Bottom Nav |
| **5. In-Run Prep (จัดกระเป๋า)** `[MVP]` | `5.6% (36 px)`: ชื่อด่าน + `1/12` + Hearts (`♥♥♥`) + Settings `⚙` | **Stage (`23.8% / 152 px`):** ฮีโร่+Block/HP ซ้าย vs ศัตรู+HP+ปุ่มส่องกระเป๋าขวา<br>**HeroBagPanel (`35.0% / 224 px`, Cell `28×28`):** ฝาบน `▤`, เกจ **`◆ 5/5`** Pet Energy, Pet 3 ช่อง / ตัวกระเป๋าซ้าย (Art แยก 3 ขนาด) + ขวา **Free-Form Side Storage** (ลายเส้นทแยง ไม่มีเส้นตาราง) | **Shop (`23.8% / 152 px`):** 4 แท่นเปลี่ยนสีตาม Rarity + `[🪙 X] [🔒]` แยกรายช่อง + เรตดรอปสด (`80%/20%/0%`) + `↻1G` *(ไม่มีปุ่ม +1G)*<br>**Footer (`11.8% / 76 px`):** Gold, Map, **`START BATTLE`** (เปลี่ยนเป็น `Drag to Sell 🪙 +X` ตอนลาก), Codex *(รวม `640 px`)* |
| **6. In-Run Battle (Live)** `[MVP]` | `5.6% (36 px)`: ชื่อด่าน + `1/12` + Settings `⚙` | **EnemyBagPanel (`22.5% / 144 px`, Cell `24×24`):** กระเป๋าศัตรู ($6\times5$) สไลด์เปิดด้านบน<br>**ArenaStage (`35.3% / 226 px`):** Nameplate+CP 2 ฝั่ง, แอนิเมชันสู้, แถบ Block / Cushion / **HP + เส้น HP Cap + `[Bleed]`** / Buff Stack<br>**Control Strip (`5.3% / 34 px`):** นาฬิกานับถอยหลัง `⏱ 30:00 → 00:00` (แดงช่วง `10s` สุดท้าย = `Berserk`) + `||` (Pause), `▶` (`1x`), `>` (`2x`), **`🔒` (`3x` ล็อกปลดด้วย Gamepass)**, **`Skip Battle`** | **HeroBagPanel (`31.3% / 200 px`, Cell `24×24`):** กระเป๋าแสดงแฟลชขาวและตัวเลขเด้งบน `SourceItemUID` + พื้นที่ Side Storage ด้านขวาแปลงเป็น **Live Buff/Debuff Panel** *(รวม `640 px`)* |
| **7. Shop (Meta)** `[Meta Core]` | `6%`: Gems / Keys | 5 Sub-tabs (`Equipment` / `Packages` / `Resources` / `Cards` / `Funds`): กระเป๋า 3 คลาส (`24/36/48 ช่อง`), `Special Treasure Chest` (3 วัน, 6 S-Epic, Pity `10/40`, สะสม `180`), ตู้มาตรฐาน, `Pet Nest` — **โชว์ `% Drop Rate` ทศนิยมชัดเจนทุกตู้** | Bottom Nav 5 แท็บ |
| **8. Dungeons, Clan & Arena** `[Post-Launch]` | `6%`: Tickets / Medals / Clan Coins | **Tower of Trials** (วน 12 ชั้น, ห้ามซื้อของ/ห้ามกด Pet Active, Boss x-10 แจก `+10 Tickets` ทะลุเพดาน + `Gold Keys`), **Daily Dungeons**, **Dragon's Blessing** (3 Presets/ฮีโร่), **Clan** (Info / Donate / Clan Shop เท่านั้น), **Async PvP Arena**, **Rankings** (First Clear + ส่องกระเป๋า Top 100) | Bottom Nav 5 แท็บ |

### โครงสร้าง Overlay Modals ทั้ง 6 หน้าต่าง
1. **Hero Detail Modal:** สไปรต์ทะลุกรอบบนพื้น Halftone, ริบบิ้น 2 ชั้น, `Supply Ability`, **Skill Links (`★4`/`★8`)**, `Supplies` (`★1/3/5/7`), `Ownership Effect`, `SKINS`, `EQUIP` / `RANK UP` / `BLESSING`, ปุ่มปิด `X`
2. **Gear Detail Modal:** Mini-Blueprint แสดงทรงไอเท็ม + Socket `○`, ปุ่มลูกศรลง **Gear Reset** (คืนขั้น `+` เป็น **Scroll เกรดเดียวกัน**), 4 สเตตัส, ไอคอนกดดู **Active Skill** (3 โหมด), `Effects by Grade`, `EQUIP`
3. **Pet Detail Modal:** `LV.XX/100` + **Reset Level**, `HP`/`ATK`, `Active Skill` + `◆` Mana Cost, `Ownership Effect`, `Effects by Grade`, `UNEQUIP` / `LEVEL UP` / `RANK UP`
4. **In-Run Item Inspector + Recipe Drill-Down:** ซ้อนเฉพาะโซน Stage ด้านบน (ไม่บังกระเป๋า), แสดง Rarity+ราคา, 4 สเตตัส (สีเขียวสดเมื่อได้บัฟ Socket), **Inline Keyword Glossary**, Tag + Lock + ปุ่ม `📖` กาง `Item Merging Recipe` และเด้ง **Recipe Ingredient Bubble**
5. **Codex Modal:** Grid `10 คอลัมน์` Bin-Packed (Virtualized), 3 สถานะ (**สีสด** / **สีเทา** / **เงาทึบ**), กรอง 4 คลาส + Set/Cumulative Rewards
6. **Settings Modal (`⚙` / `≡`):** Slider เสียงแยก 3 แชนเนล (`Master`, `BGM`, `SFX`), Toggle **`Low VFX / Hide Floating Text`** (สำหรับมือถือเก่า), Toggle `Auto-Cast Pet`, ช่องกรอก `Promo Code`, ปุ่ม `Abandon Run` (พร้อมป๊อปอัปแจ้งคืน `3/5 Energy` หากอยู่ Round 1 ก่อนสู้), และ `Event Records`

### รายละเอียดโหมดย่อยบนหน้า Lobby (`Adventure`)
* **Expedition (Idle Patrol):** สะสมรางวัลออฟไลน์ตามเวลาจริงสูงสุด **`24 ชั่วโมง`** (รับได้ตลอดเวลาฟรี) ของรางวัลประกอบด้วย `Coins`, `Pet Food`, `Enhancement Stones` และสุ่ม `Common/Uncommon Gear` โดยสเกลตาม Chapter สูงสุดที่ผ่าน; **Monthly Card** เพิ่มรางวัล `+20%`
* **Chapter Breakthrough:** เส้นรางวัล Milestone ถาวรเมื่อผ่าน Chapter หลัก (ทุก 1 หรือ 5 Chapter) แจก `Gems`, `Keys` และ `Gear Blueprints`
* **Star Challenge:** โหมดลงซ้ำ Chapter ที่ผ่านแล้วพร้อมเงื่อนไข **3 ดาว** (เช่น ผ่านด่านโดยไม่เสียหัวใจ, ชนะภายในเวลาที่กำหนด) เพื่อรับรางวัล Milestone ดาว; แม้เก็บครบ 3 ดาวแล้วก็ยังกดลงซ้ำเพื่อฟาร์มรางวัลตาม Chapter สูงสุดที่ผ่านได้
* **Limited Rush Event:** อีเวนต์จัดอันดับและ Milestone หมุนเวียนตามรอบเวลา (`Chapter Rush`, `Tower Rush`, `Pet/Egg Rush`, `Blessing Rush`, `Artifact Rush`) แข่งสะสมแต้มจากการใช้ทรัพยากรนั้นๆ

---

## 3. ระบบ Grid, กระเป๋า 3 ขนาด, Socket (`◇`→`◆`), Deferred Merge & Micro-UX `[MVP]`

### 3.1 โครงสร้างกระเป๋า 3 ขนาด (Art แยกแต่ละระดับ)
* **ตารางฐาน:** สูงสุด $8 \times 6 = 48$ ช่อง + **Free-Form Side Storage** ด้านขวา (`64×168 px` ลายทแยง ไม่มีเส้นตาราง, ย่อไอเท็มที่ `16×16` scale เพื่อพักของทรงใดก็ได้ เก็บข้ามรอบได้แต่ไม่ทำงานตอนสู้)
* **สถานะช่องใน `GridMath.luau`:** แยกชัดเจนเป็น `Unlocked` กับ `Locked_BackpackTier` โดยวาด Pixel Art กรอบกระเป๋าแยก 3 ขนาด:
  * **Base (Starter):** `24 ช่อง` (ฟรี)
  * **Rare Backpack:** `36 ช่อง` (`3,500 Gems`)
  * **Legendary Backpack:** `48 ช่อง` เต็ม $8 \times 6$ + ช่องเสริมพลังประจำคลาส (Robux Gamepass)
* **การแมป Permanent Gear 6 ช่องเข้ากระเป๋า:** เมื่อเริ่มรอบ Gear ทั้ง 6 ช่องถูกแปลงเป็น `InRunItemInstance` ที่มี Flag `IsPermanentGear = true` (ห้ามใช้เป็นวัตถุดิบ Merge ผิดสูตร, ขายออกจากรอบได้ `+1G` โดยไม่หายจากบัญชี) โดยระดับ `Grade` ของ Gear จะกำหนด **`ActiveSkill.Tier`** (`Epic = Tier 1`, `Epic+1/+2 = Tier 2–3`, `Legendary = Tier 4–5`, `Mythic = Tier 6` ปลดล็อกโบนัสเช่น `Skill DMG is doubled`)

### 3.1.1 ข้อกำหนดชุดไอเทมในรัน (Deck 96)

* ใช้ [Full Item Catalog Deck](overgeared_full_item_catalog_deck.html) แทนชุดเดิมทั้งชุด รวมถึง ID ที่ซ้ำกัน `fire_scroll`, `arcane_barrage` และ `venom_quiver` ให้ใช้ค่า Deck ทั้งหมด กระเป๋ายึดเกม 24/36/48 ช่อง วาดกรอบเฉพาะพื้นที่ปลดล็อก
* 96 ชิ้น แบ่งเป็น Base 36, Tier 1 จำนวน 31 และ Tier 2 จำนวน 29 มี 60 สูตรผสมแบบสองชิ้น ลำดับวัตถุดิบไม่มีผล Tier ของสูตรแยกจาก rarity ของสินค้า
* ข้อมูลรันจริงอยู่ใน `DeckItems.luau` และ `RecipeCatalog.luau` เวลาใช้หน่วย tick, เปอร์เซ็นต์เก็บเป็นสัดส่วน, Block อิง ATK และ Heal อิง Max HP สถานะหลายตัวทำงานตามลำดับใน Deck เก็บเป้าหมาย Self/Enemy แยกกัน
* Socket ใช้ตำแหน่งที่หมุนตามไอเทม ช่องว่างใน Hollow-O ใส่ไอเทมได้จริง ListenHit ทำงานเมื่อมีของตรงเงื่อนไขต่ออยู่เท่านั้น แยกผลแต่ละตำแหน่งออกจากผลเปิดไฟต์ ActivateTarget เรียกเฉพาะเวท TriggeredOnly ด้วย ICD 3 ticks กรณีช่อง Trigger ให้ Haste ใช้กับตัวร่ายที่มีคูลดาวน์
* เซฟเก่าแมป ID ก่อนใช้งาน คง UID และราคาที่จ่ายจริง ของที่ขนาดใหม่วางไม่ได้ย้ายไปที่พักของ ส่วนร้านที่มีของนอกกลุ่มให้สุ่มช่องนั้นใหม่

### 3.2 ระบบ In-Run Merge (Deferred Orthogonal Hub-and-Spoke Graph)
1. **Preview Link:** แตะ/ลากไอเท็มที่มีคู่สูตร → ลาก **เส้นประสีฟ้า (Cyan Dashed Line)** เชื่อมคู่ผสมทั้งในกระเป๋าและบนแท่นร้านค้า 4 ช่อง
2. **4-Way Orthogonal Adjacency Only:** วัตถุดิบต้องสัมผัสกันใน **4 ทิศ (บน/ล่าง/ซ้าย/ขวา) เท่านั้น — ห้ามเฉียงมุม** โดยสูตรหลายชิ้นทำงานแบบ Hub-and-Spoke Graph
3. **Explicit Pair Locking & Solid Gold Link:** ล็อกคู่ที่จะรวมตั้งแต่วินาทีที่วาง (เรียงความสำคัญ: ชิ้นที่เพิ่งวางล่าสุด หรือทิศ บน → ขวา → ล่าง → ซ้าย) วาด **เส้นทึบสีทอง** เฉพาะคู่ที่ถูกล็อกจริง พร้อมป้ายความคืบหน้า `(X/Y)`
4. **Deferred Post-Battle Synthesis:** วัตถุดิบทำงานแยกชิ้นในไฟต์รอบนั้น และ **รวมร่างอัตโนมัติหลังสู้จบ 1 รอบ**
5. **Instant Merge Exception (เฉพาะ Pet):** **`Mimic`** (`◆ 1`) รวมทุกคู่ที่ติดเส้นทองทันที / **`Mini Mimic`** สุ่มรวม 1 คู่ทันที
6. **Overflow Safety (`Free-Form Side Storage` + `Temporary Overflow Queue`):** ลบวัตถุดิบแล้ววางผลลัพธ์ลง Anchor → ถ้าใหญ่ขึ้นลองขยับ/หมุน → ถ้าแน่นส่งลง **Free-Form Side Storage** ด้านขวา (เก็บข้ามรอบได้ไม่หาย) → กรณีพิเศษโหมดล็อกค่อยใช้ Overflow Queue ชั่วคราว

### 3.3 Micro-UX (`BagDragController.luau`) & Socket Roles
* **Custom Pointer State Machine (`UserInputService`):** ใช้แทน `UIDragDetector` + ฟังก์ชันกลาง `ScreenToVirtual(screenPos)` (ลบจุดเริ่มต้น `SafeViewport` หาร `UIScale.Scale`):
  * แตะสั้น ($<0.18\text{s}$, เลื่อน $<8\text{px}$) = เปิด Inspector | ลากเกิน $8\text{px}$ = ยกของพร้อม **Touch Lift Offset `+52 Virtual px`**
  * หมุน 4 ทิศ ($0^\circ / 90^\circ / 180^\circ / 270^\circ$) ด้วย `R` / คลิกขวา / แตะนิ้วที่สอง / ปุ่ม Rotate + Normalize มุมซ้ายบนกลับ $(0,0)$
* **Per-Cell Collision & Live Stat Preview:** ช่องว่างขาวโปร่ง ช่องชนแดงโปร่ง; Socket เปลี่ยน `◇` → `◆` พร้อมอัปเดตตัวเลข Cooldown/DMG สีเขียวสดใน Inspector ทันที
* **4 บทบาทของ Socket (`SynergySolver`):** `ActivateTarget`, `BuffSelf`, `BuffTarget`, `ListenHit`
* **Drag-to-Sell & Anti-Arbitrage:** ยกของขึ้น → ปุ่ม `START BATTLE` แปลงเป็น `Drag to Sell 🪙 +X` โดย $\text{SellValue} = \max(1, \lfloor \text{ActualPaidPrice} \times 0.5 \rfloor)$

---

## 4. ระบบ Stamina, Hearts และเศรษฐกิจในรอบ (In-Run Economy & Curves)

### 4.1 ระบบ Stamina และ Energy ทั้ง 3 มิติ
| ระบบ | กลไกการทำงาน | สเปกสำหรับ Roblox |
| :--- | :--- | :--- |
| **1. Combat Stamina** `[MVP]` | **ไม่มีในเกมนี้** | **ไม่ใส่ Combat Stamina** ใน `CombatSimulator` |
| **2. Account Stamina** `[Meta Core]` | `Main Chapter`: **`5⚡`** \| `Boss Rush`: **`5⚡`** \| `Quick Expedition`: **`10⚡`** (สายฟรี `3/วัน` + เพิ่มรอบด้วย **Robux / Monthly & Lifetime Pass**) \| Quit Round 1 ก่อนสู้คืน `3/5⚡` | เพดานเริ่มต้น **`50/50`** (Offline Regen **`1 หน่วย / 6–8 นาที`** = เต็มใน 6–8 ชม.) คำนวณด้วย `os.time()` + โหมด **Practice / Low-Yield Run** ตอน Energy หมด |
| **3. Pet Energy (`◆ 5/5`)** `[MVP]` | แตะการ์ด Pet ตอน Prep เพื่อจ่ายแต้มใช้งาน (`Mimic ◆1`, `Phoenix ◆3`) | เก็บ `PetEnergyCurrent`, `PetEnergyMax (5)` และ `ResetPolicy ("PerBoss" \| "EveryNRounds" \| "OncePerMode")` |

### 4.2 กติกาหัวใจชีวิต (Hearts) และเศรษฐกิจในรอบ (In-Run Gold & Shop)
* **Hearts (ชีวิตใน Chapter 12 Rounds):** เริ่มต้น **`3 Hearts`** (แพ้ 1 รอบเสีย `1 Heart` และยังคงได้รับ Gold รอบถัดไปเพื่อปรับบิลด์สู้ใหม่; หากเหลือ `0 Hearts` สามารถกด **Revive 1 ครั้ง/รอบ** ด้วย `100 Gems` เพื่อรับ `+1 Heart` คืน หรือจบ Run รับรางวัลตาม Round ที่ผ่าน)
* **In-Run Gold ต่อรอบ:** เริ่ม Round 1 ที่ **`8 Gold`**; หลังจบแต่ละรอบรับ $\text{RoundGold}(R) = 6 + \lfloor R / 2 \rfloor$ (`+2 Gold` หากเป็น Mini-Boss/Boss)
* **ค่ารีโรลร้านค้า (ตาม Patch 1.36.0):** เริ่มต้น **`1 Gold`** และ **เพิ่มขึ้น `+1 Gold` ทุกๆ 10 ครั้งที่รีโรลในรอบเดียวกัน** (รีเซ็ตกลับเป็น `1 Gold` เมื่อขึ้นรอบใหม่; ใน Arena เพิ่มทุก 50 ครั้ง)
* **ป้ายลดราคา `SALE` & Special Shop:** โอกาสออกป้าย `SALE` (ลด 50%) อยู่ที่ **`12%`/ช่อง**; **Special Shop** (มีโอกาสขายไอเท็มที่ Merge แล้ว) เปิดได้จากสกิล Pet **`Geezer`** หรือสุ่มเกิดในรอบก่อนบอส (Round 5 / 11)
* **Shop Pool ในรัน** ทุกช่องที่สุ่มใหม่ใช้ Base ของอาชีพที่เล่น 60% และ Universal 40% (ในโค้ดใช้ `Neutral`) ไม่มีของอาชีพอื่น แต่ละกลุ่มมี 9 ชิ้น คงการล็อกสินค้าเดิมและระบบ SALE
* **น้ำหนักก่อนเลือกสินค้า** สุ่ม rarity แยกจากอาชีพ หากสุ่มได้ Epic ให้หยิบ Common จากกลุ่มเดิมตามกติกาเดิม เพราะไม่มี Base Epic ใน Deck ตารางด้านล่างเป็นน้ำหนักก่อนแปลง หน้าร้านแสดงอัตราจริง C/U/R ในรอบ 5–7, 8–10, 11–12 เป็น 45/35/20, 37/35/28, 35/30/35 ตามลำดับ
* **เป้าหมายบาลานซ์** คงราคาตาม Deck ให้มีทั้งบิลด์ประหยัดและบิลด์ลงทุนสูง วัดพลังพื้นฐานด้วยฮีโร่ ค่าสเตตัส อัปเกรด และชุดคู่ต่อสู้เดียวกัน บิลด์แพงควรแข็งแกร่งกว่าโดยเฉลี่ย บิลด์ราคาถูกมีโอกาสพลิกด้วยตำแหน่ง Socket การใช้ช่องและการอัปเกรด ห้ามเพิ่มตัวคูณชนะตามเงินที่จ่าย
* [ ] วัดผลแยก Chapter, Boss, Arena และ Tower ด้วยหลาย seed บันทึกต้นทุน โอกาสประกอบทันรอบ ดาเมจ เวลารอดและอัตราชนะ ตรวจว่าแต่ละบิลด์มีโหมดที่เด่นและไม่มีบิลด์เดียวครองทุกโหมด
#### ผลทดสอบบิลด์ตั้งต้น

รัน `lune run tools/DeckBalance.luau` เพื่อเปรียบเทียบชุดสำเร็จทั้ง 9 ชุด ใช้ HP 4,500, ATK 225, Block 150, Crit 8% เท่ากัน ไม่ติดฮีโร่ สัตว์เลี้ยงหรืออุปกรณ์ถาวร แต่ละชุดใช้ตำแหน่งเดียวที่วางได้จริง เน้นเปิดเวทและเชื่อม Socket สลับฝั่งครบทุกคู่ ใช้ seed 1–50 ต่อคู่ ผลในตารางนับเฉพาะฝั่งผู้เล่น ชนะเมื่อ KO หรือมีสัดส่วน HP เหลือมากกว่าหรือเท่ากันที่ 30 วินาที บอสใช้กติกา Chapter 1 รอบ 12 ต้นทุนรวมราคาวัตถุดิบ Base ก่อน SALE ไม่รวมรีโรล

| ชุด | Gold | ดวลชนะ / 400 | บอสชนะ / 50 |
|---|---:|---:|---:|
| Viper Sanctum Ambush | 39 | 68 | 35 |
| Gale Starshot Sniper | 41 | 380 | 50 |
| Pyromancer Meteor Wall | 41 | 244 | 37 |
| Hollow-O Juggernaut Spike | 42 | 44 | 3 |
| Crimson Bloodforge Bruiser | 42 | 36 | 16 |
| Grand Arcane Sanctum | 45 | 327 | 50 |
| Colossus Titan Wall | 48 | 302 | 50 |
| Solar Phantom Evasion | 52 | 182 | 42 |
| Singularity Cataclysm | 60 | 179 | 39 |

**ยังไม่ผ่านเป้าหมายบาลานซ์โดยรวม** Gale Starshot ชนะดวล 95% ขณะที่ Singularity ชนะ 44.75% ภายใต้เงื่อนไขนี้ ทดสอบหลายตำแหน่งและระดับอัปเกรดก่อนตัดสินใจปรับค่า โดยเฉพาะความเร็วโจมตีของธนูและความถี่ที่ไม้เท้าเรียกเวท ผลนี้ยังไม่ครอบคลุมต้นทุนการสุ่มร้านหรืออัตราชนะจริงในแต่ละโหมด

* **ตาราง Shop Rarity Weights ตาม Round (1–12):**

| Round | Common | Uncommon | Rare | Epic |
| :--- | :---: | :---: | :---: | :---: |
| **Round 1–2** | `80%` | `20%` | `0%` | `0%` |
| **Round 3–4** | `60%` | `30%` | `10%` | `0%` |
| **Round 5–7** | `40%` | `35%` | `20%` | `5%` |
| **Round 8–10** | `25%` | `35%` | `28%` | `12%` |
| **Round 11–12** | `15%` | `30%` | `35%` | `20%` |

---

## 5. สูตรคำนวณ Combat Engine, CP และ Scaling Curves `[MVP]`

### 5.1 สูตรค่าพลังตั้งต้น 3 ค่า และ Combat Power (CP)
$$\text{TotalATK} = (\text{HeroATK} + \text{GearSlotATK} + \text{PetATK} + \text{TrainingATK}) \times \left(1 + \sum \% \text{ATK}_{\text{own/grade/art}}\right)$$
$$\text{MaxHP} = (\text{HeroHP} + \text{GearSlotHP} + \text{PetHP} + \text{TrainingHP}) \times \left(1 + \sum \% \text{HP}_{\text{own/grade/art}}\right)$$
$$\text{InitialBlock} = \text{TrainingBlock} + \text{GearBlock} + \text{StartOfBattleBlock}$$
$$\text{CP} = \text{round}\left(0.45 \cdot \text{MaxHP} + 2.8 \cdot \text{TotalATK} + 0.60 \cdot \text{InitialBlock}\right) \times \left(1 + \text{SkillTierBonus}\right)$$

### 5.2 สูตรสเกลพลังมอนสเตอร์ และ Meta Upgrade Curves
* **Chapter 1 · Monster Balance Lab** ใช้ `src/Shared/Configs/MonsterBalance.luau` เป็นตารางรายด่านแทนตัวคูณร่วมเดิมของ Chapter 1 ค่าอื่นของ Chapter ที่ยังไม่เปิดเป็นข้อเสนอเดิมเท่านั้น
  - HP คุมระยะเวลายืนของมอน ATK คุมแรงกดดันและยังใช้กับ Block ที่ไอเทมสร้างตามสูตรเดิม ส่วน Initial Block กำหนดแยกและคงค่าก่อนปรับ
  - Defense ปรับเฉพาะ Damage Reduction ของการโจมตีตรงตาม Patch 1.34 ใช้ ATK จาก Loadout ที่เซิร์ฟเวอร์ยืนยันก่อนเริ่ม Run เป็นตัวแทนระดับอัปเกรด กำหนด `gap = clamp(1 - ATK / recommendedAtk, 0, 1)` และ `DR = min(0.75, baseDR + 1.5 × gap)` เมื่อขาด ATK 10% จึงเพิ่ม DR 15 จุดเปอร์เซ็นต์ ค่า DR และเกณฑ์เป็นค่าทดลอง
  - เป็นเพดานแบบค่อยเป็นค่อยไป ยังเล่นและชนะด้วยกลยุทธ์ได้ ไม่มีการล็อกด่าน การคำนวณ Poison, Burn, Spike, การฮีล และ Block ตามไอเทมยังเหมือนเดิม ผู้เล่น ATK สูงกว่าเกณฑ์ไม่มีการเพิ่มพลังมอนตาม
  - ตัวอย่าง R12 เมื่อ ATK 120 ขึ้นไป DR 12% เมื่อ ATK 85 DR 55.75% ทั้งสองกรณี HP 48,000 ATK 139 และ Initial Block 537
  - ผังมอน 6×5 กำหนดใน `Chapter1Config.luau` ปรับจุดเชื่อม R2, R7, R8 และ R11 ให้ไอเทมเสริมทำงานจริง R9 ต้องล้มมอนภายใน 35 วินาทีเช่นเดียวกับทุกด่าน ค่า ATK ต่ำเพราะ Briar Mail สะสม Spike ทุกครั้งที่ถูกโจมตี

| R | ประเภท | HP | ATK | Block | DR พื้นฐาน | ATK แนะนำ | เป้า (วิ) |
|---|---|---:|---:|---:|---:|---:|---:|
| 1 | Normal | 1050 | 100 | 90 | 0% | 70 | 5–8 |
| 2 | Counter | 1800 | 115 | 103 | 0% | 75 | 5–8 |
| 3 | Assassin | 2450 | 145 | 115 | 0% | 80 | 5–8 |
| 4 | Swarm | 4800 | 110 | 128 | 0% | 85 | 8–12 |
| 5 | Debuffer | 6000 | 130 | 140 | 0% | 90 | 8–12 |
| 6 | Mini Boss | 14900 | 111 | 237 | 4% | 96 | 15–20 |
| 7 | Debuffer | 17300 | 205 | 166 | 3% | 98 | 12–15 |
| 8 | Caster | 19600 | 155 | 178 | 4% | 102 | 12–15 |
| 9 | Tank | 25800 | 12 | 191 | 6% | 106 | 15–20 |
| 10 | Assassin | 31000 | 125 | 203 | 7% | 110 | 15–20 |
| 11 | Berserker | 43800 | 123 | 216 | 9% | 115 | 18–23 |
| 12 | Boss | 48000 | 139 | 537 | 12% | 120 | 25–30 |

* **การทดสอบ** เปิด `Start Simulator.bat` แล้วเลือก Monster Balance Lab หรือใช้ `node simulator/benchmark.mjs 100` ตามด้วย `node simulator/report.mjs` เพื่อสร้างผล 9 Build × กระเป๋า 24/36/48 × 100 Seed จาก R1 จนชนะหรือหมด 3 Hearts ใช้ Test E HP 1,800 ATK 120 Block 150 Crit 8% ไม่มี Gear, Pet และ Hero Passive ทดลองมอนบนเว็บโดยเปลี่ยน HP และ ATK เป็นเปอร์เซ็นต์ได้โดยไม่บันทึกทับเกม
  - ดูค่าเฉลี่ย มัธยฐาน สัดส่วนไฟต์ในช่วงเป้า อัตราชนะ และสาเหตุเสียหัวใจแยกตามด่าน ขนาดกระเป๋าและ Build รวมการลองใหม่ในสถิติไฟต์ แต่การผ่าน Chapter นับต่อ Run ใช้ `node simulator/benchmark.mjs 100 52345` ตรวจ Seed ชุดอื่น
  - การตรวจ Balance ไอเทมรอบถัดไปให้ตรวจ Juggernaut กับ Spike ที่ R9, Pyromancer กระเป๋า 24 ช่องที่ R10 และความต่างระหว่าง Colossus/Gale กับ Build อื่น รวมทั้ง Vamp ของบอสที่ฟื้นตาม HP สูงสุด ก่อนตัดสินใจปรับไอเทม

* **Gear Slot Upgrade (`Lv.1–100`):** $\text{Stones}(L) = \lfloor 2 + 0.6 \cdot L^{1.2} \rfloor$, และทุกๆ 10 เลเวล ($L \bmod 10 == 0$) ใช้ $\text{Blueprints} = 1 + \lfloor L / 10 \rfloor$
* **Hero Shards (`0★ → 9★`):** `50 → 50 → 100 → 150 → 200 → 250 → 300 → 400 → 500` Shards
* **Pet Treats (`Lv.1–100`):** $\text{Treats}(L) = \lfloor 15 \cdot L^{1.15} \rfloor$ | **Training Coins (`Lv.1–1500`):** $\text{Coins}(L) = \lfloor 100 \cdot L^{1.28} \rfloor$

### 5.3 ระบบเวลา Integer Tick, Cooldown Carryover และ Berserk (Zero Float Drift)
ใช้ **จำนวนเต็ม Integer Tick ล้วน 100%** ($1\text{ Tick} = 50\text{ms}$, $20\text{ Ticks} = 1\text{s}$):
* **Adventure** ใช้เวลา 35 วินาที (700 Ticks) เริ่ม Berserk เมื่อผ่าน 20 วินาที (400 Ticks) เหลือ 15 วินาที คง ICD 3 Ticks และ Periodic Bucket 40 Ticks
* **TimeoutPolicy** ทุกด่าน R1–R12 รวม R9 ใช้ `DefeatAt35s` ต้อง KO ภายใน Tick 700 ถ้าทั้งคู่ยังอยู่ให้แพ้ `TimeoutLoss` เสีย 1 Heart ไม่มีต่อเวลาหรือเทียบ HP โหมดอื่นใช้กติกาเดิม
* **ความเร็วและตัวสะสมคูลดาวน์แบบ Fixed-Point (สเกล 100) + Cooldown Carryover & ICD Gate:**
  $$S_{\text{mult}} = \text{clamp}\left(1 + 0.01 N_{\text{swift}} - 0.01 N_{\text{freeze}} + \sum \% \text{Haste}_{\text{socket}}, \; 0.20, \; 5.00\right)$$
  $$\text{TargetCharge} = \max\left(300, \; \text{BaseCD}_{\text{ticks}} \times 100\right), \quad \text{Charge}_{t+1} = \text{Charge}_{t} + \text{round}\left(100 \times S_{\text{mult}}\right)$$
  * ทุก Tick (เมื่อไม่ติด `Stun` และสำหรับ Weapon ไม่ติด `Seal`): ลด `IcdRemaining = math.max(0, IcdRemaining - 1)` แล้วบวก `Charge`
  * **Trigger Condition:** ทำงานเมื่อ `Charge >= TargetCharge` **และ** `IcdRemaining == 0` เท่านั้น; เมื่อทำงานให้เก็บเศษ Haste แบบ Deterministic ด้วย `Charge = math.min(TargetCharge - 1, Charge - TargetCharge)` (กันยิงเบิ้ลใน 1 Tick) และตั้ง `IcdRemaining = 3`
  * หาก `Charge >= TargetCharge` แต่ยังติด `IcdRemaining > 0` ให้ Clamp `Charge = TargetCharge` รอจน ICD หมด

### 5.4 Hit Resolution Pipeline, Patch 1.34.0 Damage Order & Status Matrix
1. **Hit Check (รวม `Focus` & `Agility` ตาม Patch 1.34.0):**
   $$P_{\text{hit}} = \text{clamp}\left(\text{BaseAcc}_{\text{item}} + \text{BonusAcc}_{\text{focus}} - 0.01 N_{\text{dodge}} - \text{BonusEva}_{\text{agility}}, \; 0.15, \; 1.00\right)$$
   *(ข้ามหาก `AlwaysHits = true`)*
2. **Patch 1.34.0 Official Damage Order (`AdditionalDMG` บวกก่อน `FinalDmgMult`):** โอกาสคริฐาน $0\%$, ตัวคูณฐาน $200\%$:
   $$D_{\text{base\_hit}} = \text{TotalATK} \times k_{\text{item}} \times \left(1 + \sum \% \text{Dmg}_{\text{socket/class/charge}}\right) \times M_{\text{crit}}$$
   $$D_{\text{scaled}} = \left(D_{\text{base\_hit}} + \text{AdditionalDMG}\right) \times \text{FinalDmgMult} \times M_{\text{berserk\_direct}}$$
   โดย $M_{\text{crit}} = 1.0$ (ไม่คริ) หรือ $2.0 + \text{BonusCritDMG}$ (คริ)
3. **Immunity & DR Floor:** `Invincible` = $0$, `Weapon Immunity` = $1$, และ $D_{\text{final}} = D_{\text{scaled}} \times \max(0.25, 1 - \text{DMGReduction})$
4. **Absorption Order:** **`Waterdrop Cushion` → `Block` → `HP`** (ค่าเริ่มต้น `Poison`, `Burn`, `Spike` ติด `Block` ปกติ — ทะลุ `Block` เฉพาะมี `Piercing` เช่น `Rose`); กรณีมี `HP Cap` + `[Bleed]` แปลงเลือดที่เสียเป็น `[Bleed]` ค้างไว้ซึ่งล้างได้ด้วยการฮีล
5. **Lethal Damage Trigger Order (Patch 1.39.0):** เอฟเฟกต์ `"When taking lethal DMG"` (เช่น `Invincible`, `Revive`, โล่กันตาย) ทำงาน **ครั้งเดียวต่อเหตุการณ์ถึงตาย** เรียงลำดับตายตัว **`Hero Passive → Pet Passive → Row-Major Items (1..48)`** ก่อนตัดสินแพ้/ชนะ กันบั๊กทริกเกอร์ซ้ำหรือ Log แพ้ผิดพลาด

| สถานะ | จังหวะทำงาน (Integer Tick) | สูตรคำนวณต่อครั้ง | หมายเหตุ (Wiki & Patch Verified) |
| :--- | :--- | :--- | :--- |
| **Poison** | ทุก `40 Ticks` ($2.0\text{s}$) | $0.10 \times \text{TotalATK}_{\text{src}} \times N_{\text{poison}}$ | **คูณ `2×` ตอน `Berserk` ($t \ge 400$)** (ไม่ซ้ำซ้อนกับ $M_{\text{berserk}}$); ติด `Block` ปกติ |
| **Burn** | เมื่อเป้าหมาย **ถูกโจมตี** (สุ่มติด `50%`) | $0.10 \times \text{TotalATK}_{\text{src}} \times N_{\text{burn}}$ | **ไม่ลด/ไม่ใช้ Stack**, ใช้ Server PRNG, คูณ $M_{\text{berserk}}$ ช่วง Berserk |
| **Spike** | เมื่อผู้ถือ **ถูกโจมตี** (สุ่มติด `50%`) | $0.10 \times \text{TotalATK}_{\text{def}} \times N_{\text{spike}}$ | **ไม่ลด Stack**, จำกัดสูงสุด **`5` ครั้ง / `40 Ticks` ($2.0\text{s}$)**, คูณ $M_{\text{berserk}}$ |
| **Vamp** | เมื่อผู้ถือ **โจมตีโดน** (สุ่มติด `50%`) | $0.01 \times \text{MaxHP} \times N_{\text{vamp}} \times (1 - R_{\text{heal}})$ | **ไม่ลด Stack**, ใช้ Server PRNG; ฮีลเกินแปลงเป็น Block/Cushion ตามไอเท็ม |
| **Regen** | ทุก `40 Ticks` ($2.0\text{s}$) | $0.01 \times \text{MaxHP} \times N_{\text{regen}} \times (1 - R_{\text{heal}})$ | โดนลดผลด้วย `Heal Reduce` |
| **Swift / Freeze** | คงอยู่ตลอดไฟต์ | $+1\%$ / $-1\%$ ความเร็วต่อสแตก | $\text{clamp}(0.20, 5.00)$ |
| **Heal Reduce** | ผลติดตัว/ดีบัฟ | $R_{\text{heal}} = \min(0.80, \sum R_i)$ | เพดานลดฮีลสูงสุด $80\%$ |
| **Seal / Stun** | นับลดทีละ `1 Tick` | หยุดการบวก `Charge` | `Seal` หยุดอาวุธ, `Stun` หยุดทั้งกระเป๋า |
| **Berserk** | เริ่มที่ **`Tick 400`** (`10s` สุดท้าย) & ทุก `40 Ticks` | $M_{\text{berserk}}(t) = 1 + 0.15 \times \left(1 + \lfloor (t - 400) / 40 \rfloor\right)$ | แรงขึ้น **`1.15×` ทันที** ที่ `t = 400` (+`0.15×` ทุก $2\text{s}$), ยิง `ON_BERSERK_ENTER`, คูณ `Poison ×2` และคูณ `Direct/Burn/Spike` ด้วย $M_{\text{berserk}}$ |

* **4 โหมดไอเท็ม & Deterministic Rules:** `Cooldown`, `TriggeredOnly`, `StartOfBattle`/`TimedOnce`, และ **Gear Active Skill 3 โหมด** (`TimeCooldown`, `GaugeCharge 100%`, `BerserkTrigger`); **ห้ามใช้ `pairs()`**, วน Row-Major `1..48`, สลับ Initiative คู่/คี่, `MAX_CHAIN_DEPTH = 4`, `16 Actions/Tick`

---

## 6. ระบบ Meta-Progression, Robux Catalog, BG/VFX และ Audio

### 6.1 ระบบ Meta-Progression (`Meta Core` vs `Post-Launch`)
* **Heroes & Skill Links `[Meta Core]`:** เริ่ม Rare **`Fighter`**; Base Supply Ability: Rare `5`, Epic `8` (`+1/★` ถึง `9★`); **Skill Links (ปลด `★4` / `★8`):** ดึงสกิลติดตัวจากฮีโร่ตัวอื่นใน **คลาสเดียวกัน** มาใส่ได้ (ห้ามใส่ซ้ำสกิลเดิมของฮีโร่ตัวเดียวกัน)
* **Permanent Gear `[Meta Core]`:** 6 ช่อง (`1 Weapon`, `1 Shield`, `2 Rings`, `2 Gloves`), Slot `LV.100`, Fuse `Common → Mythic`, ปุ่ม **Gear Reset** คืนขั้น `+` เป็น **Scroll เกรดเดียวกัน**
* **Pets (`LV.100`), Training (`LV.1500`), 2 Account Presets, Daily/Weekly Quests, Promo Codes, Mailbox, 7-Day Attendance `[Meta Core]`**
* **Endgame `[Post-Launch]`:**
  * **Dragon's Blessing:** `Lv.1–9` (5 ช่อง, `10 Class Gems` + `+1 Seal Stone`/ล็อก), `3 Presets/ฮีโร่`
  * **Artifact & Pray (ไม่มี Showcase):** สุ่ม `Pray` (`1 Holy Fire` / `1,500 Gems`, Pity `50`), `50 Shards` กด `Restore`, อัป **`★1–10`** ด้วย Shards (`20 → 30 → 40 → 50 → 60 → 80 → 100 → 120 → 150 → 200` Shards), เชื่อมสกิลคู่ S-Weapon; **แหล่งหา `Holy Fire` ทดแทน Showcase:** `Clan Shop` (Lv.6+), `Artifact Rush Event`, รางวัล `Weekly Quest` ขั้นสูงสุด และ `Tower of Trials` Boss Milestones
  * **Gear Disassembly & Crafting (Ch.50+), Auras (`LV.80`), Skins (`0★–5★`) + Skin Skills & `[Bleed]`, Tower of Trials, Daily Dungeons, Endless Tower, Async PvP Arena, Clan (Info/Donate/Shop), First Clear Rankings + Top 100 Inspect, Codex Set Rewards**

### 6.2 Robux Product Catalog (Gamepasses vs Developer Products — ไม่มี Ads)
* **ตู้สุ่มมาตรฐาน (โชว์ `% Drop Rate` ทศนิยมชัดเจนทุกตู้):** `Adventurer's Chest` (`Silver Key`/`80 Gems`), `Epic Supply Chest` (`Gold Key` เท่านั้น, S-Epic `0.4%`), `Legendary Treasure Chest` (`Legendary Key`/`300 Gems`, Pity `10/40`, S-Epic `0.65%`), `Special Treasure Chest` (3 วัน, 6 S-Epic, Pity `10/40`, สะสม `180`), `Pet Nest` (`Pet Egg`, Mythic `0.05%`)

| ประเภทสินค้า Roblox | รายการสินค้า | สิทธิประโยชน์ / ราคาแนะนำ (Robux) |
| :--- | :--- | :--- |
| **Gamepass (ถาวร)** | `Battle Speed 3x` | ปลดล็อกปุ่มความเร็ว `3x` (แทนช่อง `🔒` บน Control Strip; `1x`/`2x` ใช้ได้ฟรี) (`199 R$`) |
| **Gamepass (ถาวร)** | `Legendary Backpack (Class)` | ปลดล็อกกระเป๋า `48 ช่อง` เต็ม $8\times6$ แยกตามคลาส (`399 R$/คลาส`) |
| **Gamepass (ถาวร)** | `Lifetime VIP Card` | แจก `800 Gems + 10 Energy` รายวันตลอดชีพ (`999 R$`) |
| **Gamepass (ถาวร)** | `Cosmetic Bag Skins / Titles` | สกินลายกระเป๋าและฉายาพิเศษ (`149–299 R$`) |
| **DevProduct (ซื้อซ้ำ)** | `Gems Packs` | แพ็ก Gems 5 ระดับตั้งแต่ `80` ถึง `4,500 R$` (First-Buy x2) |
| **DevProduct (ซื้อซ้ำ)** | `Monthly Card (30 Days)` | Unlimited Quick Expeditions + Max Energy `+20` + Expedition `+20%` (`299 R$`); ต่ออายุแบบสะสมเวลา (`max(os.time(), current) + 30×86400`), เมื่อหมดอายุเก็บ Energy ส่วนเกิน `>50` ไว้และพัก Regen จนกว่า `<50` |
| **DevProduct (ซื้อซ้ำ)** | `Quick Expedition / Energy Refill` | ซื้อโควตา Quick Expedition เพิ่ม (`+2 ครั้ง`) หรือเติม `+30 Energy` (`49–79 R$`) |
| **DevProduct (ซื้อซ้ำ)** | `Chapter / Level Funds` | ปลดล็อกแถวรางวัลพรีเมียมตามความคืบหน้า (`399 R$`) |

### 6.3 ฉากหลัง (BG), VFX และ Audio Cue Table `[MVP]`
* **2D Parallax BG (4 เลเยอร์):** Sky (`0.05x`), Far (`0.25x`), Mid (`0.55x`), Ground (`1.00x`) + Shopkeeper + 5 Biomes
* **Audio Engineering:** 4 `SoundGroup` (`Master` → `BGM`, `CombatSFX`, `UISFX`), Cooldown `0.06s`, **Max Polyphony `6 ช่อง`**, Pitch RNG `0.93–1.07`, ล็อกเร่งเสียงสูงสุด `1.15x` ตอน `3x`
* **Audio Cue Table:**
  * *UI & Bag:* `ui_pick` (ผ้าใบเบา), `ui_drop_ok` (คลิกไม้แน่น), `ui_drop_err` (ทุ้มตื้อ), `ui_rotate` (กลไกสั้น), `ui_socket_link` (กระดิ่งไล่คีย์), `ui_merge_done` (ตีเหล็ก+วิ้ง), `ui_buy`/`ui_sell` (เหรียญ), `ui_reroll` (สับไพ่)
  * *Combat & Status:* `atk_slash`, `atk_blunt`, `atk_bow`, `atk_magic`, `hit_crit` (โลหะแหลม), `hit_block` (โล่กังวาน), `hit_dodge` (วืดลม), `fx_poison`, `fx_burn`, `fx_freeze`, `fx_heal`, `fx_berserk` (คำราม)
  * *BGM (4 Loops, Crossfade `0.8s`):* `bgm_lobby` (`105 BPM`), `bgm_prep` (`115 BPM`), `bgm_battle` (`138 BPM`), `bgm_boss` (`152 BPM`)

---

## 7. สถาปัตยกรรม Server, Performance, Security & DevOps

### 7.1 Multi-Place Type B (Pooled Public Server) & Anti-Rollback
* **Lobby Place (Full Write):** `ProfileStore:StartSessionAsync()`, Short-Key Compression, `SchemaVersion` + `ProfileMigrations.luau`, `ProcessedMatchIds` Ring Buffer 50, `profile:Save()` หลังธุรกรรมสำคัญ + `OnAfterSave` (Debounce `6–10s`), Read-Only Safe Mode เมื่อ DataStore ติด `CriticalState`
* **Two-Phase Energy Commit & Pooled Handoff:** หัก Energy + บันทึก `PendingMatch` → เขียน `MatchToken` (TTL `120s`) ลง `MemoryStoreService` → `TeleportAsync` ไป **Pooled Public Server (15–25 คน/ห้อง)** + `SetTeleportGui()` → Sub-Place **ตรวจยืนยัน `Snapshot.UserId == player.UserId` จาก `MemoryStoreService` เสมอ (ห้ามเชื่อ `TeleportData` ดิบ)** และมาร์ก `"CONSUMED"` ทันทีที่โหลด Round 1 เสร็จ (หลุดก่อนเข้าด่านคืน Energy อัตโนมัติ)
* **In-Game Sub-Place (Read-Only):** เซฟ `ActiveRunKey` (TTL `30–45 นาที`) ทุกจบรอบ + `game:BindToClose()` → ส่ง Delta Rewards กลับด้วย `ProfileStore:MessageAsync()` (ส่งผู้เล่นกลับ Lobby หลังจบ Run เพื่อกันคิว `MessageAsync` สะสม) → กลับ Lobby เจอ `ActiveRunKey` เด้ง Modal `Resume Run` / `Abandon Run` (หาก `ActiveRunKey` ถูก Evict ให้ปิดรอบอย่างปลอดภัยโดยไม่เบิ้ลรางวัล และคืน `PendingMatch` เฉพาะกรณี Token ยังไม่ `"CONSUMED"`)

### 7.2 Performance (60 FPS), Security & Admin QA Console
* **Performance:** `CharacterAutoLoads = false`, `AssetPreloader.luau`, 100% Object Pooling (`FloatingTextPool 40`, `ItemFlashPool 20`, `MergeLinePool 15`, `GhostCellPool 16`), ห้าม `UIGridLayout`/`CanvasGroup` บนกระเป๋า/ฉากสู้, Frame Batching, Virtualized Scrolling, Dynamic `buffer`, Server Simulation Queue (`3–4 ไฟต์/เฟรม`)
* **Security & LiveOps:** 4-Layer Validation (`NaN` Guard → State Machine → Distinct UID → `PlayerMutex`), Idempotent `ProcessReceipt`, Push Kill-Switch (`MemoryStore` + `MessagingService:SubscribeAsync("GlobalKillSwitch")`), **`TextChatService`** 100%, Server-Minted Arena Snapshot, Shadow-Ban บอท
* **Admin QA Console (เฉพาะ `AdminUserIds`):** คำสั่ง Slash/GUI สำหรับเสกไอเท็มลงกระเป๋า (`/giveitem`), เสก Gold/Energy (`/setgold`, `/setenergy`), ข้าม Round (`/skipround 12`), รัน `CombatFuzzTester` และสั่งเทสต์ `GlobalKillSwitch`

---

## ✅ 8. Task Breakdown ครบทั้ง 6 เฟส (Obsidian Checklist)

### 🟢 Phase 1: Grid, Custom Drag, Socket Core & Mobile Performance `#mvp`
- [ ] ตั้งค่า `Players.CharacterAutoLoads = false`, ล็อกภาษาอังกฤษ (MVP), ล็อก Platform เฉพาะ Mobile / Tablet / PC
- [ ] สร้าง `SafeViewport` ($9:16$, Virtual `360×640`) + `UIScale` + `PillarBackdrop` + `ScreenInsets` หลบรอยบาก
- [ ] สร้างปุ่ม 9-Slice Pixel Art 4 ทรง + Typography 5 ระดับ + `AssetPreloader.luau` + Texture Atlas (**1px Edge Extrude + 2px Padding**)
- [ ] วาด Pixel Art กระเป๋าแยก 3 ขนาด (`24 / 36 / 48` ช่อง, native `16×16` cell) + `HeroBagPanel` (ฝา `◆ 5/5`, Pet 3 ช่อง, ตาราง `math.round()` Prep `28×28` / Battle `24×24` ไม่ใช้ `UIGridLayout`/`CanvasGroup`, **Free-Form Side Storage**)
- [ ] เขียน `ItemSchema.luau` (รองรับ `IsPermanentGear` & `ActiveSkill.Tier`) และ `GridMath.luau` (`Unlocked`/`Locked_BackpackTier`, หมุน 4 ทิศ)
- [ ] เขียน `BagDragController.luau` (**Custom Pointer State Machine** + `ScreenToVirtual()` + Touch Lift `+52 Virtual px` + Multi-touch Rotate) + `GhostCellPool (16)` + `SynergySolver.luau` (`◇`→`◆`, Live Green Stats)

### 🟢 Phase 2: Integer-Tick Combat Engine, Dual-Bag Replay & Fuzz Test `#mvp`
- [ ] เขียน `BoardCompiler.luau` (รวมสูตร CP) และ `CombatSimulator.luau` แบบ **Integer Tick ล้วน 100%** ($1\text{ Tick}=50\text{ms}$, ICD `3`, Adventure Clock `700 Ticks / 35s`, Berserk `400 Ticks / 15s left`, ไม่มี Overtime, `Cooldown Carryover + ICD Gate`) — *ไม่มี Combat Stamina*
- [ ] ใส่ Deterministic Tie-Breaking (ห้าม `pairs()`, Row-Major `1..48`, สลับ Initiative คู่/คี่), 4 โหมดไอเท็ม, Gear Active Skill 3 โหมด, **Patch 1.34.0 Damage Order** + Status Matrix (`Spike` cap `5/40 Ticks`, `Poison ×2` Berserk, non-consuming `Burn/Spike/Vamp 50%`) + **Lethal DMG Priority Order** (`Hero → Pet → Row-Major`)
- [ ] ใส่ Guardrail (`MAX_CHAIN_DEPTH = 4`, `16 Actions/Tick`) + **Server Simulation Queue** (`3–4 ไฟต์/เฟรม`)
- [ ] เขียน `EventLogCodec.luau` (Dynamic `buffer`) + **`CombatFuzzTester.luau`** (10,000 รอบ)
- [ ] เขียน `BattleReplayer.luau` (Frame Batching, Dual-Bag $6\times5$ Cell `24×24`, Morphing Buff Tray, `⏱ 30:00 → 00:00`, `|| / ▶ 1x / > 2x / 🔒 3x`, `Skip Battle`) + `FloatingTextPool (40)` & `ItemFlashPool (20)`

### 🟢 Phase 3: In-Run Loop, Explicit Merge, FTUE & MVP Content `#mvp`
- [ ] เขียน `RunSessionService.luau` (12 Rounds, `3 Hearts` + Revive, Shop Rarity Weights 1–12, Reroll +1G ทุก 10 ครั้ง, `SALE 12%`, `🔒`, 4-Layer Validation, `ActualPaidPrice`)
- [ ] เขียน `MergeEngine.luau` (4-Way Orthogonal Hub-and-Spoke, **Explicit Pair Locking**, `MergeLinePool`, Deferred Post-Battle Merge, **Temporary Overflow Queue**)
- [ ] ทำ `Pet Energy (◆ 5/5)` + `Mimic (◆1)` Instant Merge + `Drag-to-Sell`
- [ ] สร้าง `ItemInspector` + `Codex Modal` (Virtualized) + `Settings Modal` (`Low VFX`, Audio Sliders, `Abandon Run`) + `Admin QA Console`
- [ ] สร้าง **Interactive FTUE Tutorial** (Ch.1 Round 1–3) + Progressive UI Unlock + `ParallaxController` + `AudioController` (ครบ Audio Cue Table + Polyphony Cap 6)
- [x] เปลี่ยนชุดไอเทมในรันเป็น Deck 96 ชิ้น 60 สูตร ปรับ Chapter 1 และตรวจตำแหน่งศัตรูทั้ง 12 รอบในกรอบ 6×5
- [ ] ตรวจการผูก **`AnalyticsService`** (4 Funnels)

### 🟡 Phase 4: Multi-Place Type B (Pooled), Meta RPG, Stamina & Robux Shop `#meta-core`
- [ ] แยก Rojo `lobby.project.json` & `subplace.project.json` + **`StudioMockBridge.luau`**
- [ ] ตั้งค่า **Lobby Place** (`ProfileStore`, Short-Key, `ProfileMigrations.luau`, `ProcessedMatchIds` Ring Buffer 50, Save หลังธุรกรรมสำคัญ + Read-Only Safe Mode)
- [ ] ทำ **Two-Phase Energy Commit** (`PendingMatch` → `MatchToken` → **Pooled Public Server 15–25 คน** + `SetTeleportGui` → `"CONSUMED"` → `ActiveRunKey` + `BindToClose` → `MessageAsync` + **Lobby Resume/Abandon Modal**)
- [ ] เขียน **`StaminaService.luau`** (`50/50`, Regen `1/6–8 นาที`, Chapter `5⚡`, Boss Rush `5⚡`, Quick Expedition `10⚡`, Quit Refund `3/5`, Practice Mode)
- [ ] เขียน **Push Kill-Switch** (`MemoryStore` + `MessagingService:SubscribeAsync("GlobalKillSwitch")`)
- [ ] สร้าง `BottomNav`, `Screen_Adventure` (แชท **`TextChatService`**, `Expedition 24h`, `Chapter Breakthrough`, `Star Challenge`), `Screen_StagePrep`, `Screen_Item` (`2 Presets`, Hero `0★–9★` + Skill Links, Gear 6 ช่อง Slot `LV.100` + Distinct UID Fuse + Scroll Reset, Pet `LV.100`), `Screen_Progression` (Training `LV.1500`), Quests, Promo Codes, Mailbox, 7-Day Attendance
- [ ] สร้าง `Screen_Shop` (แสดง `% Drop Rate` ทศนิยมทุกตู้) + Idempotent `ProcessReceipt` + **Robux Product Catalog** (Gamepasses + DevProducts)

### 🔵 Phase 5: Competitive Modes, Blessing & Social `#post-launch`
- [ ] **Async PvP Arena** (Server-Minted Snapshots, แพ็ก 15–20 บิลด์/Key + RAM Cache) + Arena Shop
- [ ] **Tower of Trials** (120 ชั้น วน 12 ชั้น, ห้ามซื้อของ/Pet Active, Boss x-10 แจก `+10 Tickets` ทะลุเพดาน) + Daily Dungeons + Limited Rush Events
- [ ] **Dragon's Blessing** (`Lv.1–9`, `3 Presets/ฮีโร่`), **Clan** (Info / Donate / Clan Shop — *ไม่มี Clan Raid*), First Clear Rankings + Top 100 Inspect + **Shadow-Ban**, Codex Set Rewards

### 🟣 Phase 6: Endgame & LiveOps Expansion `#post-launch`
- [ ] **Artifact & Pray** (ไม่มี Showcase, `★1–10` ด้วย Shards, S-Weapon Synergy, แหล่งหา `Holy Fire` ทดแทน)
- [ ] **Gear Disassembly & Crafting** (Ch.50+, `12 Epic → 1 Legendary Prototype`), **Auras (`LV.80`)**, **Skins (`0★–5★`) + Skin Skills (`Quest→Reward`)**, **`[Bleed]` & HP Cap UI**, Endless Tower, ขยายครบ 26 ฮีโร่และ 5 Biomes
## 9. งานหลังเกมเสร็จ

- [ ] QoL หลังเปิดเกม แสดงตำแหน่งและเงารูปทรงผลลัพธ์ Merge ก่อนผสม พร้อมเตือนเมื่อพื้นที่ไม่พอ
- [ ] QoL หลังเปิดเกม เพิ่ม Recipe Tree ใน Codex แสดงต้นทาง ปลายทาง และวัตถุดิบที่มี
- [ ] งานลำดับสุดท้าย เมื่อระบบเกมพร้อมแล้ว เพิ่มตัวอย่างการจัดวางจริงใน Deck พร้อมการหมุนและการตรวจ Synergy บนกระเป๋าเกม
