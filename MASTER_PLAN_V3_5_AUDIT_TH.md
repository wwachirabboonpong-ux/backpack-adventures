# Overgeared Hero — ตรวจความคืบหน้าเทียบ Master Plan v3.5

ขอบเขตคือไฟล์บนดิสก์ ณ เวลาตรวจ รวมไฟล์ที่ยังไม่ commit ใน src/ 64 ไฟล์และ tests/ 8 ไฟล์ เทียบกับ overgeared_roblox_master_plan_obsidian.md หมวด 1–8 ลำดับด้านล่างตรงกับ checklist หมวด 8 ทั้ง 29 ข้อ เลขบรรทัดอ้างถึงไฟล์ตอนตรวจ

**เกณฑ์** ผ่านระดับโค้ด = พบกลไกหลักของข้อนั้นและหลักฐานจากการอ่านหรือทดสอบ, บางส่วน = มีงานแล้วแต่ยังขาดองค์ประกอบหรือการเชื่อมต่อ, รอยืนยัน = ต้องทดสอบใน Studio หรือระบบจริงเพิ่มเติม แต่ละข้อมีขนาดต่างกัน จึงไม่แปลงจำนวนข้อเป็นเปอร์เซ็นต์ความพร้อมเปิดเกม

## สิ่งที่ควรแก้ก่อนทดสอบกับผู้เล่นจริง

1. **การเริ่มและจบรัน** — Lobby/Server/MatchHandoffService.luau:27–34, 126–183 ใช้ SUBPLACE_ID = 0 ทำให้เข้า mock แม้อยู่นอก Studio และแจก 180 Coins, 15 Gems และ 2 Stones สำหรับรันปกติทันที ควรจำกัด mock ให้ Studio และปิดการเริ่มรันหากยังไม่ตั้ง Place ID ฝั่ง SubPlace ไม่มีเส้นทางส่งผลจริงผ่าน ProfileStore:MessageAsync() หรือกลับ Lobby เมื่อจบ
2. **ข้อมูลเซฟและรางวัล** — Lobby/Server/ProfileManager.luau:75, 150–174 ใช้ DataStore lock เอง หาก callback ยกเลิกด้วย return nil เพราะ lock เปลี่ยน เจ้าตัวตรวจเพียง pcall สำเร็จแล้วรายงานว่าเซฟผ่าน อีกทั้ง MatchHandoffService:152 ไม่ตรวจผลเซฟก่อนส่งผู้เล่น ต้องยืนยันการบันทึกก่อนเดินหน้าธุรกรรมและทดสอบรับผล matchId ซ้ำ
3. **ข้อมูลที่ใช้สู้** — SubPlace/Server/init.server.luau:54–59 ตรวจ token แต่ละทิ้ง _snapshot จากนั้น RunSessionService.luau:209, 694–724 เริ่มด้วย Base และสร้าง HP/ATK/Block ตามรอบ จึงยังไม่สะท้อนชุดที่เลือกใน Lobby ควรทดสอบสองบัญชีที่อัปเกรดต่างกันแล้วตรวจค่าสเตตัสจริงใน replay
4. **การกู้รันและ Energy** — Lobby/Client/LobbyUI.luau:381–383 ปุ่ม Resume ส่ง StartRun 1 ซึ่งเข้าทางหัก Energy ใหม่ SubPlace/Server/init.server.luau:71–74 ล้างข้อมูลเมื่อออก MatchTokenHandler.luau:98–139 ไม่เก็บกระเป๋า ร้านค้า หรือสถานะ RNG และผลหลังสู้ส่งตรงโดยไม่ผ่าน sendState ควรแยกหลุดกับจบรัน เก็บ checkpoint หลังสู้ และทดสอบ reconnect หลัง token อายุ 120 วินาทีหมดแล้ว โดยต้องไม่คืนหรือหักพลังงานซ้ำ
5. **สิทธิ์ระหว่างรัน** — SubPlace/Server/init.server.luau:99–130 และ RunSessionService.luau:574–586, 646–657 ยังเปิดเริ่มใหม่และเปลี่ยนระดับกระเป๋าโดยไม่ผูกสิทธิ์กับโปรไฟล์ Revive เพิ่มหัวใจโดยไม่หัก 100 Gems ตรวจสิทธิ์และค่าใช้จ่ายที่เซิร์ฟเวอร์ก่อนเสมอ
6. **ก่อนเปิดขาย** — Shared/Configs/MetaCatalog.luau:551–611 มี 8 productId เป็น 0 ทั้งหมด Lobby/Server/EconomyService.luau:678–724 ยังไม่มีการให้สิทธิ์ Chapter Fund และบันทึก purchaseId ในหน่วยความจำก่อนยืนยันเซฟ หากเซฟล้มเหลวแล้ว retry ในเซสชันเดิมอาจตอบ PurchaseGranted ก่อนข้อมูลถาวรสำเร็จ ต้องทดสอบ save failure, retry และ rejoin ก่อนเปิดรับเงินจริง

## Phase 1 — กระเป๋าและมือถือ

| ข้อ | สถานะ | หลักฐานและส่วนที่เหลือ |
|---|---|---|
| 1.1 | บางส่วน | init.server ทั้งสอง Place ปิด CharacterAutoLoads แล้ว UI หลักภาษาอังกฤษ รอยืนยันการจำกัดแพลตฟอร์มในค่าของ Experience |
| 1.2 | บางส่วน | UILayoutController และ LobbyLayoutController มี viewport, scale และ safe insets ต้องเช็กขอบจอจริงและภาพเสาด้านข้าง |
| 1.3 | บางส่วน | UITheme, AssetPreloader มีแล้ว AssetRegistry:12–69 ยังเป็นช่องว่าง ButtonSliceCenter ใช้ 6,6,26,26 แผนใช้ 6,6,18,18 ขาด atlas ต้นฉบับและการตรวจขอบภาพ |
| 1.4 | บางส่วน | BackpackTiers, HeroBagPanel, BattleReplayer มีพื้นที่ 24/32/38/48 ช่องและ side storage ไม่มีภาพกระเป๋าจริงทั้งสี่แบบ ไม่พบการสร้าง UIGridLayout หรือ CanvasGroup ในแผง |
| 1.5 | ผ่านระดับโค้ด | ItemSchema, GridMath รองรับ tier, rotation, permanent gear และ active skill มี 125 checks ด้าน GridMath |
| 1.6 | ผ่านระดับโค้ด | BagDragController แปลงพิกัด ยกสัมผัส 52 และหมุนได้ GhostCellPool 16 และ SynergySolver 24 checks รอยืนยัน multi-touch และสี preview บนมือถือ |

## Phase 2 — ต่อสู้และ replay

| ข้อ | สถานะ | หลักฐานและส่วนที่เหลือ |
|---|---|---|
| 2.1 | ผ่านระดับโค้ด | Constants:33–41, BoardCompiler, CombatSimulator ใช้ 20 ticks/s, ICD 3, bucket 40, clock 600, berserk 400, cap 1200 มี carryover และ CP |
| 2.2 | บางส่วน | มี damage order, lethal priority, initiative, status, Spike cap และเงื่อนไขสกิล 3 แบบใน CombatSimulator:374–527 ต้องผูก gear และ passive จริงจาก loadout รวมถึงทดสอบครบทุกโหมด |
| 2.3 | ผ่านระดับโค้ด | จำกัด chain 4 และ 16 actions/tick คิว SimulationQueue จำกัด 4 งานต่อ Heartbeat งบ 8 ms รอวัดโหลดจริง |
| 2.4 | ผ่านระดับโค้ด | EventLogCodec และ CombatFuzzTester ผ่าน 10,000 รอบ ในจำนวนนี้ตรวจ codec 400 รอบ |
| 2.5 | บางส่วน | BattleReplayer มี dual bag, เวลา, pause, speed, skip และ pool 40/20 แต่ speed3xUnlocked ตั้ง false ค้างที่บรรทัด 264 รอเชื่อม Gamepass และวัด 60 FPS / instance churn |

## Phase 3 — Chapter 1 และการเล่นในรัน

| ข้อ | สถานะ | หลักฐานและส่วนที่เหลือ |
|---|---|---|
| 3.1 | บางส่วน | มี 12 รอบ 3 หัวใจ ราคา SALE 12% ล็อกร้าน reroll และตรวจ UID/ตัวเลข ยังขาดต้นทุน Revive และ PlayerMutex ครบเส้นทาง |
| 3.2 | บางส่วน | MergeEngine ผ่าน 137 checks มี preview เส้นทองและ merge หลังสู้ แต่คำนวณคู่ใหม่จาก lastPlacedUid ตอนสู้จบ ยังไม่พบการเก็บคู่ที่ผู้เล่นยืนยันหรือคิว overflow แยกจากถาด ดู MergeEngine:327 และ RunSessionService:732 |
| 3.3 | บางส่วน | Pet Energy 5, Mimic ใช้ 1 และขายตาม actualPaidPrice มีแล้ว ต้องผูกกับสัตว์ที่ใส่จริงและนโยบายรีเซ็ต |
| 3.4 | บางส่วน | HeroBagPanel:1603–1691 มี inspector และสูตรย่อ CodexModal สร้างรายการใหม่ SettingsModal ใช้ปุ่มปรับเสียง ยังขาด drill-down, virtualization, abandon พร้อมคืนพลังงาน และคำสั่ง QA setenergy/fuzz/kill-switch |
| 3.5 | บางส่วน | ParallaxBackdrop และ AudioController มีโครง แต่ ID เสียงว่าง ยังไม่พบ FTUE โต้ตอบรอบ 1–3, progressive unlock และ BGM crossfade ครบ |
| 3.6 | บางส่วน | StarterItems 10 + ItemCatalog 20, RecipeCatalog 12 สูตร และ Chapter1Config มีแล้ว AnalyticsHelper:19–36 ใช้ LogCustomEvent สี่ชื่อ ยังไม่ใช่ funnel ที่ติดตามลำดับและตรวจรับข้อมูลจริง |

## Phase 4 — Lobby และการส่งข้อมูล

| ข้อ | สถานะ | หลักฐานและส่วนที่เหลือ |
|---|---|---|
| 4.1 | ผ่านระดับโค้ด | แยก Rojo สองไฟล์ build ผ่านทั้งคู่ มี mock อยู่ใน MatchHandoffService ต้องจำกัดการใช้งานตามข้อเร่งด่วน |
| 4.2 | บางส่วน | มี migrations, read-only และ ring buffer ยังไม่ใช้ ProfileStore:StartSessionAsync(), OnAfterSave และ short-key ตามแผน |
| 4.3 | บางส่วน | มี PendingMatch, MemoryStore, ตรวจ userId และ CONSUMED ใน MatchTokenHandler:59–84 ขาดการกู้รันจริง ส่งผลกลับ และ SetTeleportGui รอยืนยัน pooled 15–25 คน |
| 4.4 | บางส่วน | StaminaMath และ EconomyService มี regen, expedition และ practice ต้องเชื่อม refund จากการออกจริงและตรวจ Boss Rush |
| 4.5 | ผ่านระดับโค้ด | KillSwitchService เริ่มใน Lobby มีจุดตรวจ matchmaking, gacha และ shop รอทดสอบ push ข้ามเซิร์ฟเวอร์ |
| 4.6 | บางส่วน | มี 5 แท็บ แชท preset, training, gear, pet, quest, mail, promo และ attendance แต่ Adventure:281 ส่ง StartRun ตรง ยังขาด Stage Prep, Breakthrough, Star Challenge และการเรียก SetHeroSkillLink จาก UI |
| 4.7 | บางส่วน | มีตู้สุ่ม 5 แบบ ระบบ pity และ ProcessReceipt ต้องต่อ product/pass จริง เพิ่มแพ็กที่ขาด และทดสอบการจ่ายรางวัลซ้ำตามข้อเร่งด่วน |

## Phase 5 — แข่งขันและสังคม

| ข้อ | สถานะ | หลักฐานและส่วนที่เหลือ |
|---|---|---|
| 5.1 | บางส่วน | ArenaService มี snapshot, cache และ shop แต่บรรทัด 304,313 ใช้ makeStandardLoadout ทั้งคู่ ยังไม่สู้ด้วยบิลด์จริงที่บันทึกไว้ |
| 5.2 | บางส่วน | มี Tower 120 ชั้น วน 12, Dungeon และ Rush แต่ไม่พบจุดเรียก ModesService.AddRushPoints จาก gameplay ต้องยืนยันการสะสมและรีเซ็ตกิจกรรม |
| 5.3 | บางส่วน | มี Blessing, Codex, ranking, inspect และฟังก์ชัน shadow ban ยังไม่พบ Clan Info/Donate/Shop ต้องยืนยัน First Clear และการจัดอันดับจริง |

## Phase 6 — Endgame

| ข้อ | สถานะ | หลักฐานและส่วนที่เหลือ |
|---|---|---|
| 6.1 | บางส่วน | Phase6Engine และ EndgameService มี Pray, Restore, อัปดาวและคำนวณโบนัส ต้องต่อผลกับ Chapter และแหล่ง Holy Fire ให้ครบ โดยเฉพาะ Clan Shop |
| 6.2 | บางส่วน | มี disassembly/craft, aura, skin, Endless Tower, Bleed/HP cap และข้อมูลฮีโร่ 26 ตัว ไบโอม 5 แบบ แต่ Chapter หลักยังใช้ Chapter1Config ไม่พบเส้นทางเล่นถึง Ch.50 ตามปกติ ต้องตรวจ replay เทียบค่า cap จริง |

## ผลตรวจซ้ำได้

- lune run แยกครบ 8 ไฟล์ใน tests/ ผ่านทั้งชุด รวม 458 checks จาก 7 specs ได้แก่ GridMath 125, SynergySolver 24, MergeEngine 137, CombatSimulator 31, Phase4Meta 45, Phase5Competitive 61, Phase6Endgame 35 และ fuzz แยก 10,000 รอบ
- stylua --check src/ ผ่าน และ selene src/ ให้ 0 errors, 0 warnings, 0 parse errors
- rojo build สำหรับ lobby.project.json และ subplace.project.json ผ่าน โดยเขียนผลในโฟลเดอร์ชั่วคราว
- ยังไม่ได้ทดสอบข้าม Place ที่เผยแพร่จริง การซื้อ การหลุดและกลับเข้า ปริมาณผู้เล่นพร้อมกัน หรือวัดเฟรมเรตมือถือ ชุดทดสอบ headless ไม่ยืนยันผลเหล่านี้
