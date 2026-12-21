# Backpack Adventures — งานค้างตาม Master Plan v3.5

## จุดบันทึกล่าสุด · Adventure 35 วินาที

รับผลทดสอบรอบนี้แล้ว ทุกด่านรวม R9 ต้อง KO ภายใน 700 Ticks ถ้าหมดเวลาเสีย 1 Heart ไม่มีต่อเวลา ทดสอบ 9 Build × 3 ขนาดกระเป๋า × 100 รอบต่อกลุ่ม บอตเดิมผ่าน 1,753/2,700 รอบ และ Adaptive Bot ผ่าน 1,964/2,700 รอบ

**งาน Balance ที่พักไว้คือสาย Spike** ตรวจ Hollow-O Juggernaut Spike แยกตามขนาดกระเป๋าและสาเหตุแพ้ที่ R9 กับ R12 ก่อนตัดสินใจปรับไอเทม รอบนี้ยังไม่เปลี่ยน Balance ไอเทม

[ผล Adaptive Bot](reports/Adaptive35Groups.csv) · [ผล Bot เดิม](reports/Control35Groups.csv) · [สรุปรายด่าน](reports/Adaptive35Stages.csv)

## บันทึกก่อนหน้า

บันทึกเมื่อ 20 ธันวาคม 2026 หลัง Sprint 1 และการปรับ Motion v2

อ้างอิง [Master Plan v3.5](overgeared_roblox_master_plan_obsidian.md) และ [กติกาโปรเจกต์](AGENTS.md) การแบ่ง Sprint 2–5 ด้านล่างเป็นลำดับงานที่เสนอ ส่วน Phase 5–6 เป็นหมวดหลังเปิดเกมตามแผนหลัก

**เริ่มครั้งถัดไป** เปิด `screenshots/gameplay ref.mp4` ดูช่วง 5.5–6.5 และ 15.4–16.4 วินาที เทียบกับ Battle ที่กำลังใช้งาน แล้วเก็บหน้าร้านค้าและหน้าต่อสู้ให้เป็นต้นแบบก่อนขยายไปหน้าอื่น ใช้ `backpack-ui` และ `backpack-motion` ช่วยตรวจ

## สถานะที่ตรวจแล้ว

- [x] มีระบบกระเป๋า ลาก วาง หมุน และระบบต่อสู้ Chapter 1 จำนวน 12 รอบ
- [x] มี Stage Prep ครบ Hero, Gear, Pet และ Supplies พร้อม 2 Presets และตรวจสิทธิ์ก่อนเริ่มด่าน มีจุดเรียก Skill Links แล้ว รายการเหล่านี้ใหม่กว่า [รายงานตรวจเดิม](MASTER_PLAN_V3_5_AUDIT_TH.md)
- [x] ปรับ Motion v2 และทดสอบใน Studio ทั้งเข้า Fight และกลับร้านค้า
- [x] มีโค้ด ProfileStore, MatchToken และ Resume พร้อมการทดสอบจำลอง
- [x] ผลตรวจในเครื่องครั้งล่าสุดผ่าน 870/870 ข้อ, Combat Fuzz 10,000/10,000 รอบ, StyLua ผ่าน, Selene 0 errors และ 0 warnings
- [ ] ยืนยันเวอร์ชัน Battle ออนไลน์ ผู้ใช้แจ้งว่า Publish ชุด Stage Prep ทั้งสอง Place แล้ว แต่ยังไม่มีการยืนยันว่า Publish `build/Motion-v2-Battle.rbxl` รอบถัดมาแล้ว ห้ามใช้ไฟล์ QA สำหรับ Publish

## Sprint 2 — ภาพและโมชั่น

- [ ] เทียบ Shop, Fight และหน้าผล Win/Lose กับ Gameplay Reference ทั้งจอมือถือและเดสก์ท็อป
- [ ] ทำ Pixel Art ต้นฉบับสำหรับชุดไอเทม Deck 96 ชิ้น, กระเป๋า 3 ขนาด (24/36/48 ช่อง) และกรอบ UI แล้วเชื่อม AssetRegistry
- [ ] ทำสไปรต์ฮีโร่ ศัตรู และสัตว์เลี้ยง พร้อม Idle, Attack, Hit และ Death
- [ ] เก็บรายละเอียดฉาก Parallax และเอฟเฟกต์ Merge, Critical, Block, Heal และ Damage
- [ ] ตรวจ Shop → Fight → Next Round ซ้ำหลายรอบ กระเป๋าและไอเทมต้องเลื่อนตรงกัน ไม่มีภาพกระโดด ตัวเลขค้าง หรืออินพุตค้างหลังกลับร้าน

## Sprint 3 — ระบบเล่นหลัก

- [ ] เก็บคู่ Merge ที่ยืนยันไว้จนจบการต่อสู้ และเพิ่มคิวชั่วคราวเมื่อกระเป๋าเต็ม ทดสอบว่าไอเทมไม่หายหรือซ้ำ
- [ ] ทำ Tutorial แบบโต้ตอบรอบ 1–3 และทยอยปลดล็อก UI
- [ ] เพิ่มรายละเอียดไอเทมและสูตรใน Inspector พร้อมปรับ Codex ให้แสดงเฉพาะรายการที่มองเห็น
- [ ] ทำ Chapter Breakthrough และ Star Challenge
- [ ] ทดสอบสมดุลทั้ง 12 รอบ รวม Mini-Boss, Boss และการเล่นแบบ Practice

## Sprint 4 — เสียงและประสิทธิภาพ

- [ ] ใส่ BGM สำหรับ Lobby, Shop, Battle และ Boss พร้อม Crossfade
- [ ] ใส่ SFX ซื้อของ วางของ โจมตี และ Merge จำกัดเสียงพร้อมกันตามแผนที่ 6 เสียง
- [ ] ตรวจ Object Pool และการสร้างหรือทำลาย Instance ระหว่างต่อสู้
- [ ] วัดเป้าหมาย 60 FPS บนมือถือจริง บันทึกรุ่นเครื่องและผล ตรวจ Safe Area, Multi-touch และตำแหน่งลากบนหลายขนาดจอ

## Sprint 5 — ทดสอบออนไลน์และเตรียมเปิดเกม

- [ ] ทดสอบ Lobby `102715763235942` → Battle `129166287070487` → Lobby ในเกมที่ Publish แล้ว
- [ ] ทดสอบหลุดแล้ว Resume, Abandon, Teleport ล้มเหลว, หักและคืน Energy รวมถึงการส่งรางวัลซ้ำ
- [ ] เชื่อม Gamepass และ Developer Products ทั้ง 8 รายการที่ยังมี productId เป็น 0 แล้วตรวจสิทธิ์และการประมวลผลใบเสร็จซ้ำ
- [ ] ทำ Analytics Funnel 4 เส้นทางและยืนยันว่ารับข้อมูลตามลำดับจริง
- [ ] ทดสอบผู้เล่นพร้อมกัน 15–25 คนและ Kill Switch ข้ามเซิร์ฟเวอร์

## หลังเปิดเกมตาม Phase 5–6

- [ ] Phase 5 ตรวจและเติม Arena, Arena Shop, Tower of Trials, Daily Dungeons, Rush Events, Dragon’s Blessing, Clan, Rankings และ Codex Rewards
- [ ] Phase 6 ตรวจและเติม Artifact, Pray, Gear Disassembly, Crafting, Auras, Skins, Bleed/HP Cap UI, Endless Tower และขยายเป็น 26 ฮีโร่ 5 Biomes

เมื่อปิดงาน ให้บันทึกวันที่ ไฟล์หรือรุ่นที่ตรวจ และหลักฐานว่าเป็นผลจากเครื่องทดสอบ Studio หรือเกมออนไลน์ แยกผลแต่ละสภาพแวดล้อมไว้ให้ชัดเจน
