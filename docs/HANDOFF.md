# Handoff – Plant Piping TH (SketchUp extension)

Summary of the previous chat so a new session can continue. Repo `artkantaphit43/-`,
branch `claude/sketchup-water-plumbing-plugin-d83v6f`, current version **1.22.1**
(`dist/artk_plant_pipe-1.22.1.rbz`) + ปลั๊กอินแยก **Steel Supports TH 2.5.3**
(`dist/artk_steel_support-2.5.3.rbz`, `src/artk_steel_support/`, docs/STEEL_SUPPORTS.md). Tests: `rake test` (401 runs, all green; ในเครื่อง cloud ไม่มีคำสั่ง rake → `ruby -Itest -e 'Dir["test/test_*.rb"].sort.each{|f| require "./"+f}'`).

**1.11.0 รวมทุก branch ของปลั๊กอินนี้ไว้ที่ branch นี้แล้ว** (งานจากแชตอื่นที่แยกออกจาก 1.6.0):
**1.6.1** (`dist/artk_plant_pipe-1.6.1.rbz`, branch `claude/sketchup-pipe-end-center-fm0hq9`) = 1.6.0 + ปลายท่อเปิดมีกลุ่ม
`Pipe End Center` (วงกลมจริง `add_arc` 360° ตรงกับ mesh + construction point) → SketchUp สแนป Center ได้เอง
(`Builder#add_end_center`). ผู้ใช้เลือกต่อจาก 1.6 เพราะไม่ชอบสีของ 1.7 (2026-10-02).
**1.6.2** (`dist/artk_plant_pipe-1.6.2.rbz`, branch `claude/sketchup-editable-pipe-fittings-pfgyf5`) = 1.6.1 + ท่อแก้ไขได้:
ปัญหาเดิม = ทุกคำสั่งอ่านเส้นแนว `cl` ไม่ใช่รูปทรง → ยืดท่อด้วย Push/Pull/Scale แล้วข้อต่อสแนปปลายเก่า, Rebuild หดกลับ.
`lib/run_edit.rb` (ย้ายจุด cl + พาวาล์ว/ซัพพอร์ต/ข้อต่อปลายท่อตาม, จุดต่อแนวอื่นล็อก; `measure_pipe` อ่านปลายท่อจาก mesh),
`su/run_editor.rb` (`RunEditor.apply/inspect/sync`, `AutoSync` = ModelObserver อ่านกลับหลังแก้ / ออกจากกลุ่มท่อ, op แบบ transparent;
`sync_context` ตอนเปิดเครื่องมือ), `su/stretch_tool.rb` (ยืด/ย้ายท่อ), คำสั่ง *ตรวจท่อ* (`Commands.check_pipes`),
ข้อต่อจากคลังที่ปลายท่อผูกกับแนวท่อ (`end_part` บน instance, `Builder#place_end_part`). อ่านกลับอัตโนมัติเฉพาะ
ปลายเปิดที่ยืด/หดตามแนว; เลื่อนข้าง/หมุน/Scale ขนาด/ยืดเข้าข้อต่อ → แจ้งเตือนแล้วกลับตามข้อมูลเมื่อ Rebuild.
pipe `geom` บันทึก `ea/eb` (ระยะท่อเข้าข้อต่อ) ตั้งแต่ 1.6.2. ยังไม่ได้ลองใน SketchUp จริง.

## ผู้ใช้ต้องการอะไร (สรุป)
- ปลั๊กอิน SketchUp (.rbz + ไอคอน) งานระบบน้ำ/ประปา/ท่อโรงงาน – ทำให้ถูกต้อง ครบ มีเหตุผล
- อุปกรณ์ต้องสมจริง **คัดลอกจากไฟล์ .skp ที่ผู้ใช้ส่งมา** (ไม่ใช่วาดเองแบบการ์ตูน) และแยกวัสดุให้ถูก
- ชอบคำตอบ **สั้น กระชับ ได้ใจความ** (ภาษาไทย)
- ไม่ชอบให้ต้องสั่งซ้ำ/เสียเครดิต – ตรวจงานให้ละเอียดก่อนส่ง (render/test)
- **สำคัญมาก: ไฟล์ที่วาดด้วยเวอร์ชันเก่าต้องใช้ต่อได้เสมอ** – ทำตาม docs/DATA_FORMAT.md ทุกครั้งที่ออกเวอร์ชันใหม่
  (ห้ามเปลี่ยน/ลบ key เดิม, ถ้าจำเป็นให้เพิ่ม step ใน DataFormat + fixture ของเวอร์ชันก่อนหน้าใน test/fixtures)
- อุปกรณ์ต้องตามมาตรฐาน – ห้ามขยายทั้งชิ้นตามท่อ ถ้าของจริงไม่ได้โตตามนั้น (ขยายเฉพาะส่วนต่อท่อ)

## สิ่งที่ทำแล้ว (ตามเวอร์ชัน)
- **v1.0–1.3**: ท่อกลวง, ข้องอ/Tee อัตโนมัติ, วาล์วหลายตระกูล, ซัพพอร์ตพื้น/แขวน 8 แบบ, สีตามวัสดุ/ตามระบบ,
  ความละเอียด 2 ระดับ, คำนวณขนาด, ไฮดรอลิก, clash, BOM (CSV)
- **v1.4**: ตัวอ่านไฟล์ .skp เอง (`tools/refs/skp_reader.rb`) + ตัวคัดลอก (`tools/refs/extract.rb`) →
  คลังอุปกรณ์จริง (`src/artk_plant_pipe/refs/refs.json|bin`, thumbs, textures) · ใช้อัตโนมัติตามวัสดุท่อ
  (GI เกลียว, เหล็ก SW/BW, PVC มอก.17, PVC Sch40, วาล์วหน้าแปลน, บัตเตอร์ฟลาย JIS10K, lug, พลาสติก) +
  หน้าแปลนประกบ · ระยะตัดท่อจากขนาดจริงของข้อต่อ · เกท > 4" ใช้โมเดล 4" ปรับสเกลตาม B16.10/B16.5
- **v1.5**: หน้าต่างตั้งค่าส่วนวาล์วเหลือแค่ "คลังอุปกรณ์จริง" · สแนปที่วงกลมปลายต่อ
  (อินไลน์ = บนท่อตรง, ข้อต่อ/ก๊อก = ปลายท่อ, เกจ = บนท่อ) · เลือกรุ่นขนาดเท่าท่อ / ปรับสเกล ·
  เพิ่มมิเตอร์น้ำ (หน้าปัด texture), ก๊อกน้ำ (ปรับเป็น ½" จริง), เกจ 0–4/6/10/16/25 bar (666 รายการ)
- **v1.6**: วาดตามเส้นไกด์ (จุด snap ใช้ตรง ๆ) · เริ่ม/จบที่ข้องอ → กลายเป็นสามทาง (ขนาดต่าง = stub + reducer) ·
  เลือกสีท่อเอง (checkbox + color picker) · HDPE แข็ง vs HDPE ม้วน (ดัดโค้ง R ≥ 25×OD SDR11 / 27×OD SDR17,
  ไม่พอ → ข้องอหลอมไฟฟ้า, BOM นับม้วน) · ป้ายช่อง "ชนิดท่อ / วัสดุ" ชัดขึ้น

- **v1.7**: มิเตอร์น้ำขนาดตาม ISO 4064 DN15–50 (ขยายเฉพาะส่วนต่อท่อ ตัวเรือน/หน้าปัดโตแบบของจริง), ก๊อก ½"–1" ·
  ระบบเวอร์ชันข้อมูล `fmt` + ตัวแปลงอัตโนมัติ (lib/data_format.rb, su/migrate.rb) + ทดสอบไฟล์จริงจาก v1.6

- **v1.8**: มิเตอร์ Woltman หน้าแปลน DN65–300 สร้างเอง (lib/meter_models.rb) ตาม ISO 4064 + EN 1092-2 PN16,
  หน้าตาตามรูปผู้ใช้ (ตัวฟ้า หัวอ่านเทา ไม่มีฝา) + หน้าแปลนประกบ
- **v1.9**: สแนป Center ปลายท่อ (เริ่ม/จบ), จบที่ปลายท่ออีกแนว = ต่อแนวเดียว · มิเตอร์ Woltman สีเหมือนวาล์ว
  (ไม่ทาสีตัวเรือน → ใช้สี valve_cast ของ instance), โบลท์ครบชุดตรงรูหน้าแปลนประกบ (Refs.flange_bolting) ·
  แก้หน้าปัดมิเตอร์สีเพี้ยน (ห้ามตั้ง color ให้วัสดุที่มี texture)
- **v1.9.1**: definition ในไฟล์ผู้ใช้ที่สร้างจากเวอร์ชันเก่าถูกใช้ซ้ำ (ชื่อเดิม) → เก็บ `rev` บน definition
  (MeterModels::REV / Refs.geometry_rev) แล้วสร้างใหม่ทับที่เดิมเมื่อเปิดไฟล์ (RefModels.stale/refresh ใน Migrate.model)
  **แก้รูปทรงอุปกรณ์ที่สร้างเองเมื่อไร ต้องเพิ่ม REV ทุกครั้ง**
- **v1.10**: ซัพพอร์ตร่วมท่อข้างเคียง (Supports.group/fill, SupportBuilder.place/adapt/create_multi) –
  ขนาน ≤5°, ช่องว่างผิว ≤ support_group_mm (600), BOP ต่าง ≤300, กว้าง ≤2.5 m, แขนเสา ≤1.2 m · packer ใต้ท่อที่สูงกว่า ·
  ซัพพอร์ตร่วมเก็บ at/dir/members/signature → adapt หลังวาดท่อ/Rebuild
- **v1.10.1**: จุดที่สแนป (เส้นไกด์/ขอบ/จุด) ใช้ตรง ๆ ทุกระบบ – ท่อระบาย (SAN/SD/V) ไม่ใส่ความลาดทับจุดสแนปแล้ว
  (ความลาดอัตโนมัติเฉพาะจุดอิสระ) + เตือนถ้าลาดน้อยกว่าขั้นต่ำ · **แก้อะไรต้องทดสอบทุกระบบ ไม่ใช่แค่น้ำประปา**
- **v1.10.2**: ปุ่ม "ดูดสีจากโมเดล" (su/color_pick_tool.rb – eyedropper ของ input color ใช้ใน HtmlDialog ไม่ได้) + ช่องรหัสสี
- **v1.11.0**: รวม branch 1.6.1 (Center ปลายท่อ) + 1.6.2 (ท่อแก้ไขได้) เข้าสายนี้ · **ไม่รวม** 1.7.0 realistic-materials
  (ผู้ใช้ไม่ชอบสี) – ถ้าจะรวม ให้ทำเป็นตัวเลือก color scheme 'realistic' ไม่ใช่ค่าเริ่มต้น ·
  ตรวจคลัง: `tools/refs/extract.rb` ปรับ circle fit (least squares), U-trap ปลายขนานกันได้, สามทางที่ไม่มีหน้าปลาย run
  (mirrored) → สกัดใหม่ทั้งหมดแล้ว**รับเฉพาะ 4 ชิ้นที่ซ่อม** (item `rev` 2 → definition เก่ารีบิวด์ตอนเปิดไฟล์) ชิ้นอื่น byte เดิม ·
  ไฟล์ต้นฉบับผู้ใช้: piping=114d1e22, pvc=15235bc6, sch40=08be19ef, valves=27c78d10, meter=d07691db, faucet=5099144e,
  gauge=3df0d85c (~/.claude/uploads) · Library: ซ่อน spool/ซ้ำ (`RefBrowser.hidden?`), ตัวกรองขนาด `fits()` (grow/range/any),
  UI กะทัดรัด (preferences_key ใหม่ → ขนาดเริ่ม 400×620)
- **v1.12.0**: ซัพพอร์ต 'column' แขนเกาะข้างเสา (`Supports.column_bracket`, `SupportBuilder.find_column`) –
  หาเสาด้วย raycast ด้านข้าง + วัดความกว้างตามแนวท่อจากด้านในวัตถุ (≤1.2 m = เสา), ย้ายจุดวางไปนอกหน้าข้างเสาที่ใกล้คลิก,
  เป็นซัพพอร์ตร่วม (create_multi) จึง adapt ได้ · Auto supports ไม่รองรับชนิดนี้ (ต้องวางตรงเสา)
- **v1.12.1**: ตัวเลือกสีของปลั๊กอินเอง (ui/settings.html: canvas SV + hue + สีสำเร็จ + รหัสสี) แทน `<input type=color>` –
  หลอดดูดสีของกล่องสีเบราว์เซอร์อ่านจอ SketchUp ไม่ได้ ผู้ใช้กดแล้วงง → ปุ่ม "ดูดสีจากโมเดล" อยู่ในตัวเลือกสีเลย ·
  ColorPickTool: ถ้า InputPoint ไม่มี face (ชี้ขอบท่อ) ใช้ PickHelper `path_at` หาสีของกลุ่ม/คอมโพเนนต์ (`color_of_paths`),
  เคอร์เซอร์ icons/eyedropper_cursor.png (hotspot 2,21) + กล่องสีตัวอย่างข้างเคอร์เซอร์ (`draw`)
- **v1.13.0**: ท่อโค้งตามเส้น – Convert Edges เก็บจุดของ Sketchup::Curve (Arc/Freehand/Bezier) + หา arc ที่ถูก explode
  (`Network.curve_points`: ≥3 จุดติดกันเลี้ยว 0.5–15° คอร์ดยาวใกล้กัน) → run key `smooth` · Network: โหนด 2 แขนที่อยู่ใน smooth
  และเลี้ยว ≤30° = `:curve` (ไม่มีข้อต่อ, trim 0) → chain ที่ต่อกันผ่าน :curve รวมเป็น piece `:curve` (points/length/radius)
  · `Mesh.sweep` (ท่อกวาดตาม polyline, mitre ring, frame แบบ parallel transport, quad ระนาบ) · `Builder.render_curve` →
  record 'pipe' + geom `path` + `bend_radius_mm` · ผู้ใช้ geom ทุกที่อ่านผ่าน `H.pipe_path` (Picker, crossing_pipes,
  auto supports `Supports.place` path, clash, run_data); RunEditor ข้ามท่อโค้ง; `Picker.run_node` ไม่นับจุดโค้งเป็นมุม ·
  เตือนรัศมี: HDPE 25×OD, PVC ~300×OD (+ >6" ไม่แนะนำ, AWWA C605/M23), โลหะ 3D, PP-R ไม่มีเกณฑ์ทั่วไป ·
  run เก่าไม่มี `smooth` → วาดเหมือนเดิมทุกอย่าง (ต้อง Convert ใหม่ถ้าอยากให้โค้ง) · ทดสอบทุกแค็ตตาล็อก×ทุกระบบ (1080 เคส)
- **v1.14.0**: ข้อต่อ HDPE 4 ระบบ (ผู้ใช้เลือกครบทั้ง 4 + อัตโนมัติตามขนาด) – `lib/hdpe.rb` (`Hdpe`): style ใน `Parts.opts(joint:)`
  :fusion / :electrofusion / :compression; ขนาด EF จาก GF ELGEF Plus (d20/63/110/160), สวมอัด/ขา butt/stub เป็นสัดส่วนประมาณ ·
  network ใช้ take ของระบบ (`Builder.fitting_takes`, tee_c ผ่าน `network_spec(spec, o)`) – EF/สวมอัด จุดตัดท่อ = ก้นปลอก, ปลอกยื่นออก ·
  ชื่อ definition มี style (+ ' | dn' เมื่อ frame Z ชี้ลง → `Hdpe.flip` ให้ขั้วไฟอยู่ด้านบน) · วาล์วบนท่อหลอม = วาล์วหน้าแปลน DN คู่ +
  stub end/backing ring (`Hdpe.flanged_valve`), สวมอัด = บอลวาล์ว PP ตัวดำฝาฟ้า · ข้อต่อตรงทุก stick (`add_stick_joints`) ·
  BOM: `fitting_desc`/`joint_desc`, `coupling`, valve `stub_ends` → แถว stub end · HDPE แข็งเพิ่มขนาด 355–630 (ISO 4427) ·
  ทดสอบ: ทุก part ปิดสนิท 97,074 solids, 648 เคสแนวท่อ (2 แค็ตตาล็อก × ทุกขนาด × 4 ระบบ × 2 LOD × 3 ระบบท่อ + tee/join/วาล์วทุกชนิด/rebuild)
- **v1.14.1**: ผู้ใช้ส่งรูปหน้างาน (สามทาง HDPE เท่าเมน + ข้อลดขั้นบันได + ท่อเล็ก, ท่อดำคาดฟ้า) → ท่อแยกที่เล็กกว่าเมนหลอม/EF
  = สามทางเท่าเมน + `Hdpe.stepped_reducer` (ขั้นตามขนาดมาตรฐานคั่นกลาง ≤3 ขั้น, ขาเล็กยาว) + ข้อต่อตามระบบท่อเล็กที่ปลาย
  (`Builder.branch_reducer` / `render_branch_reducer`; branch_c รวมความยาวข้อลด) · เมนสวมอัดยังใช้สามทางลด · join HDPE ชนหลอมทั้งสองฝั่ง
  ใช้ข้อลดขั้นบันได (ยาวสมมาตร) · แถบสีท่อ PE (`add_stripes`) เฉพาะ color scheme 'material' และไม่มีสีเอง: ฟ้า=น้ำ, น้ำตาล=ระบาย
- **v1.14.2**: Beam clamp ข้างท่ออีกเส้น → trapeze แต่ก้านแขวนยาว 0 (beam clamp นอนที่ราง) เพราะ create_multi หาโครงสร้างด้วย
  ray จากใต้ท่อ แล้วไปชนของที่ท่อแตะอยู่ (ไม่ใช่ของปลั๊กอิน) → ตอนนี้ยิงจากเหนือท่อที่สูงที่สุด +5 มม. (record_for แบบเดี่ยวก็ยิงจากหลังท่อ) ·
  trapeze เดิมที่เพี้ยนไม่แก้เอง (adapt ทำเมื่อ members เปลี่ยน) – ให้ผู้ใช้ลบแล้ววางใหม่
- **v1.15.0**: ผู้ใช้ขอ Beam clamp "2 ท่อติดกันก็ทำ 2 อัน ขนาดตามท่อ" → `Supports::EACH_PIPE = ['beam']` (เอาออกจาก MULTI_OF) ·
  `SupportBuilder.paired_records` ใส่ record เดี่ยวให้ทุกท่อใน members ที่หน้าตัดเดียวกัน (ข้ามท่อที่มีซัพพอร์ตใกล้ ≤ COVER และท่อที่มีท่ออื่นทับด้านบน) ·
  `place_each` (เครื่องมือวางทีละจุด), Auto supports เขียนทุก run ตอนท้าย (own + extra, fixed รวมจุดที่ท่อข้างใส่ให้แล้ว),
  `adapt_each` (วาดท่อใหม่ข้าง Beam clamp เดิม → ได้ของตัวเอง) · Clevis ยังเป็น trapeze เหมือนเดิม
- **v1.15.1**: Beam clamp คู่ – ท่อที่ไม่ได้อยู่ใต้คานพอดีได้ก้านสมมติ 600 มม. (ลอย) → `hang_level` ใช้คานเหนือท่อที่คลิก
  (ไม่มีก็คานต่ำสุดที่เจอเหนือท่อใดท่อหนึ่ง, ไม่มีเลยก็ระดับสมมติเดียวกันทุกท่อ) ส่ง `level:` ให้ record_for → ก้านยาวถึงคานเดียวกันทุกตัว ·
  เหล็กกลมของซัพพอร์ต (ก้าน, U-bolt, โบลต์, พุก) 16 เหลี่ยม `Supports::ROUND` → ขอบ soften (22.5° < 28.5°) ไม่เป็นเหลี่ยม
- **v1.15.2**: ผู้ใช้ลบท่อ/สามทางด้วย Delete เพื่อเดินใหม่ แต่พอวาดต่อ/rebuild ของเก่ากลับมา (render สร้างจาก cl ทั้งหมด) →
  render บันทึก `drawn` (ท่อ+ข้อต่อที่วาด) · ตอน render ครั้งถัดไป ชิ้นที่หายไป = ผู้ใช้ลบ → `RunEdit.prune` ตัด cl ใต้ท่อที่ลบ,
  ข้อต่อที่ลบ → ทุกแขนหยุดที่ปลายท่อ (ปลายเปิด), ทิ้ง supports/tees/joins/วาล์วที่ไม่อยู่บนแนว · RunEditor.sync (AutoSync, เปิดเครื่องมือ)
  render run ที่มีชิ้นถูกลบก่อน (transparent → Undo พร้อมการลบ) · AutoSync เช็ก run ที่เข้าไปแก้ข้างในเมื่อออกมา · elbow geom มี `vertex`
- **v1.15.3**: ปุ่ม "ยืด/หด/ย้ายท่อ" และ "ตรวจท่อ" ในหน้าต่างเครื่องมือ (เดิมมีแค่แถบเครื่องมือ/เมนู – ผู้ใช้หาไม่เจอ)
- **v1.16.0**: ซัพพอร์ตชนิดใหม่ `wallframe` ตามแบบที่ผู้ใช้ส่ง (ภาพแบบหมุน 90°): โครงกล่อง C4 (`Supports::C4`, `channel`,
  `wall_frame`) ยึดผนัง/เสาด้วย expansion bolt ½" 3 ตัว, ท่อในกล่องรัด U-bolt บนคานล่าง (+ packer), ท่อที่สูงกว่ากล่อง
  (`frame_shoe_base`, ฉนวน + 30 ≥ 50 มม.) วางบน T-shoe เหล็กฉากบนคานบน · `members(type: 'wallframe')` หาท่อสูงได้ถึง
  `FRAME_RISE` 1200 · `in_frame?` (ห่างเสาหลัง/≤ `FRAME_REACH` 1.5 m) · ท่อระหว่างชั้นที่รับไม่ได้ → note ·
  แก้ทั่วไป: `signature` เก็บชุดท่อก่อนกรอง (adapt ไม่สร้าง bracket/โครงใหม่ทุกครั้ง), `drop_covered(model, group)` ลบเฉพาะ
  ซัพพอร์ตเดี่ยวของท่อที่โครงรับจริง (เดิมลบของท่อที่ bracket ไม่ได้รับด้วย)
- **v1.16.1 + Steel Supports TH 1.0.0**: ผู้ใช้ขอ "ทำแยกปลั๊กอิน แต่ใช้ร่วมกับงานท่อได้ ระยะเหล็กเทียบขนาดจริง" + แบบ 4 แบบ
  (รูปแบบหมุน 90°): โครงกล่องยึดผนัง (C4", พุก 1/2" ×3, ไอน้ำบนเหล็กฉาก), ขาค้ำสามเหลี่ยม (C4"/3", พุก 3/8" ×2),
  แขวนใต้ truss (ก้าน 3/8"/1/2", U-bolt รัด chord + C รอง), วางบน truss (U-bolt รัด chord ใต้เหล็ก) →
  ปลั๊กอินใหม่ `ArtK::SteelSupport` (lib: steel ตาราง มอก./JIS + รูปตัดจริงมี fillet น้ำหนักตรงตาราง ±1%, hardware
  น็อต/แหวน/U-bolt/พุก/ก้าน, beam (ตรวจคาน/ค้ำ/พุก), details (4 แบบ), pipes (กลุ่มท่อ, fit ทรงกระบอก); su: link (API ของ
  Plant Piping), probe (raytest หาผนัง/chord บน/ล่าง), generic (ท่อทั่วไปจาก face), planner, builder (attributes,
  WF-01…, refit), place_tool, report (BOM/CSV), dialog) · Plant Piping 1.16.1: `API` module, `register_external`
  (Auto Supports เว้นจุดของปลั๊กอินอื่น – PipeBracket รออยู่), `notify_changed`/`CHANGED`, `drop_covered` รับรูปแบบเก่า
  (model, point, pipes) ที่ PipeBracket เรียก (1.16.0 ทำพัง), ซ่อนชนิด `wallframe` (ยังสร้างใหม่ได้สำหรับไฟล์ 1.16.0) ·
  `tools/build_rbz.rb` สร้างทั้งสองไฟล์ · ยังไม่ได้ลองใน SketchUp จริง: การตรวจท่อทั่วไปจาก face, raytest หา chord, preview ของ tool
- **Steel Supports TH 2.0.0**: ผู้ใช้ส่งแบบมาตรฐาน A B C D (รูป CAD มีระยะ) "ระยะขอตามนี้จริงๆ จับพิกัดกลางเสา" + ตอบคำถาม:
  แทนแบบ 1.0 ทั้งหมด (เหลือ A–D), วางได้ทั้งคลิกท่อและคลิกหน้าเสา, เหล็กตามแบบ U-bolt ตามท่อ, พุก A/B 3/8" C/D 1/2" →
  `lib/std.rb` (TYPES ระยะตามแบบ, เหล็กตั้งเอวในระนาบซัพพอร์ต มุม mitre, ค้ำยัน 45° จากโคนเสา, C: L50 seat + L100 shoe สตีม),
  `su/placer.rb` (from_pipe / from_face / refit_plan, `span` หาความกว้างหน้าเสาด้วย raytest → กึ่งกลาง, ≤ 1.2 ม. = เสา),
  `Commands.columns` (ไล่ตามแนวท่อทุก 10 ซม. หาเสา), tool/ไอคอน/หน้าต่าง A–D · แบบ 1.0 (wf/wb/th/tt) เก็บโค้ดไว้ให้ไฟล์เก่า refit ได้ ·
  การอ่านระยะจากรูป: ขนาดโครง/แขน/ระยะท่อตามตัวเลข, ตำแหน่งพุก/ท่อแบบ A, B ไม่มีตัวเลข → วัดจากรูป (A ท่อที่ 0.16, พุก 0.07/0.24 ฯลฯ)
  · ยังไม่ได้ลองใน SketchUp จริง: หาความกว้างเสา, คลิกหน้าเสา (InputPoint#face + camera.eye), จุดไกด์ (add_cpoint/add_cline)
- **Steel Supports 2.0.1**: ผู้ใช้เลือก C/D ในหน้าต่างแต่ได้ A ทุกครั้ง – ตั้งค่าเก็บเป็น JSON ด้วย write_default ซึ่ง SketchUp
  ทำเครื่องหมาย " เพี้ยน (บทเรียนเดียวกับ Plant Piping) อ่านกลับไม่ได้ → ค่าเริ่มต้น A · เก็บเป็น base64 (`settings_b64`) + จำในหน่วยความจำ ·
  ภาพผู้ใช้ขึ้น "Plant Piping TH เวอร์ชันเก่า" = ยังไม่ได้ลง 1.16.1 (ส่งให้อีกครั้ง)
- **Steel Supports 2.0.2**: "จุดคลิกต้องเป็นด้านบน" → คลิกหน้าเสา = บนสุดของซัพพอร์ต (`Std.top`: แขน A/B, คานบน C/D) ·
  ชี้ขอบ/มุมเสาได้ (หน้าตั้งของ edge ที่หันหากล้อง) · ผู้ใช้ถาม "1 2 3 4 ท่อผ่าน ออโต้มั้ย" → ใช่: U-bolt ทุกเส้นที่ผ่านจริง (เทสต์ 4 เส้น)
- **Steel Supports 2.0.3**: ผู้ใช้ชี้โดนขอบมุมเสา → รังสีวัดความกว้างที่จุดคลิกหลุดหน้าเสา → ไม่ centre ซัพพอร์ตไปอยู่ที่มุมเสา ·
  ความกว้างเสาอ่านจาก vertex ของหน้าเสาเอง (`Placer.extent`: หน้าที่คลิก / หน้าที่รังสีหาผนังชน) · รังสีสำรองลองเลื่อน ±10/±30 มม.
- **Steel Supports 2.0.4** ("ไม่ช่วยอะไรเลย"): 2.0.3 แก้ผิดจุด – ชี้ที่ขอบขวาเสา จุดสแนปอยู่บน edge ระหว่างหน้าที่เห็น (มุมเฉียง)
  กับหน้าที่หันหนีกล้อง; โค้ดเลือกหน้าด้วย |dot| กับกล้อง (ได้หน้าที่หันหนี) แล้วกลับทิศเข้าหากล้อง → โครงทะลุผ่านเสา ·
  แก้: ใช้หน้าใต้เคอร์เซอร์จาก PickHelper#picked_face (หน้าที่ผู้ใช้เห็น) ตรวจว่าจุดอยู่บนระนาบหน้านั้น, สำรอง = หน้าของ edge
  ที่หันหากล้อง (dot > 0 ไม่ใช้ abs) · เทสต์จำลองกล้องมองเฉียงจากซ้าย (fail บน 2.0.3) + ตรวจเหล็กไม่อยู่ในเสา · stub: picked_face,
  leaf_at, transformation_at, View#camera, InputPoint.next_face/next_edge · **บทเรียน: จำลองเคสจากภาพผู้ใช้ให้ fail ก่อนแก้**
- **Steel Supports 2.0.5 + Plant Piping 1.16.2** ("วางซัพพอร์ตก่อนที่ระดับที่ต้องการ แล้ววาดท่อ ให้สแนปร่วมกัน ซัพพอร์ตตรวจจับแล้ว
  ขยาย/หดทันที ท่อถึง 6"): ภาพผู้ใช้ = ท่อ 6" วาดลงจุดไกด์ของ B (จุดไกด์เดิมอยู่ที่กึ่งกลางท่อ 2") → ท่อจมในแขน, fit ไม่รับ →
  กลับเป็น U-bolt ตามแบบ (:same) · แก้: จุดไกด์/เส้นไกด์อยู่บนผิวเหล็ก (`info.rests`, ใต้ท่อ) เฉพาะตำแหน่งตามแบบที่ยังว่าง ·
  PP `API.register_rests` (LEVEL 2) + `SupportBuilder.rest_at`: เครื่องมือวาดท่อชี้บนซัพพอร์ต (instance_path) → ยกท่อขึ้น
  OD/2 + ฉนวน (สตีม C: OD/2 บน shoe) และจุดบนเหล็กย้ายเข้าแนวกึ่งกลางซัพพอร์ต (ท่อเริ่มที่เหล็กต้องตัดระนาบซัพพอร์ต) ·
  `Std.rest`, `Std.sink` (ท่อจมในเหล็กรับท่อ → ซัพพอร์ตเลื่อนลง), A/B ระยะแหวนรองฝั่งเสา = ปีกหลัง + 2 (เดิม h + 2 เข้มเกิน
  จริง – ปีกหน้าเสาตัดเฉียงจบใต้แขน) → 6" ลง A/B ได้ · แจ้งเปลี่ยนท่อเพิ่ม: แปลงเส้น (convert_selection), ยืด/ย้าย
  (RunEditor.apply) · refit ตรวจ origin + กลุ่ม 2.0.4 (ไม่มี `rests`) สร้างใหม่ · กันวนซ้ำใน refit_near
- **Steel Supports 2.0.6 + Plant Piping 1.16.3** ("วางไปแล้วระยะเคลื่อน พอวางอีกท่อเคลื่อนกว่าเดิม", ภาพ B + 6" ชิดเสา + 1½"
  ปลายแขน): (1) 2.0.5 ให้ซัพพอร์ตเลื่อนลงเมื่อท่อจมในเหล็ก (`Std.sink`) → ทุกท่อที่วาดไม่ได้ยกขึ้นพา B ลงต่อ ขัดกับที่ผู้ใช้ต้องการ
  ("วางซัพพอร์ตที่ระดับที่ต้องการ") → **ยกเลิก: ซัพพอร์ตไม่เลื่อนเอง** ท่อจมในเหล็กแจ้ง "จมในเหล็ก N มม." และ U-bolt ตามแบบ
  (fallback) ไม่ใส่ทับท่อนั้น · (2) ท่อวางตรงจุดที่คลิกบนแขน (ชิดเสา / ปลายแขน) ไม่ใช่ตำแหน่งตามแบบ → `Std.rest` เลือก
  ตำแหน่งตามแบบที่ใกล้สุดภายใน `SNAP` 120 มม. ที่ยังว่างและท่อขนาดนั้นลงได้ (`fit` + ไม่ชนแหวนรองของท่อข้าง ๆ),
  ไม่มี = ตรงที่ชี้ · PP ส่ง `{ od:, ins: }` ให้ rest block (อาร์กิวเมนต์ที่ 4) · tooltip "วางบนซัพพอร์ต B-01 ที่ 0.20 ม. จากหน้าเสา" ·
  refit เทียบ notes ด้วย (หมายเหตุใหม่ถูกเขียน) · **บทเรียน: "วางซัพพอร์ตที่ระดับที่ต้องการ" = ห้ามขยับซัพพอร์ตเอง**
- **Steel Supports 2.0.7 + Plant Piping 1.16.4** (ภาพ: 6" สแนปเส้นไกด์ด้านหน้าซัพพอร์ต แต่กึ่งกลางท่ออยู่บนเส้น = จมในแขน;
  ผู้ใช้เสนอ "จุดเส้นวางท่อใช้เป็นท้องท่อแทน" = ที่ออกแบบไว้แล้ว แต่ไม่ทำงานในโปรแกรมจริง): สแนปเส้น/จุดไกด์ด้วย inference
  SketchUp อาจไม่ให้ `InputPoint#instance_path` (ฟอรัม: path ว่างได้) → 1.16.3 ข้าม (`return nil if path.empty?`) ·
  แก้: PP เรียก rest hook แม้ path ว่าง · Steel `Builder.rest_at(..., model:)` ไม่มีซัพพอร์ตใน path → หาจากตำแหน่ง
  (`frames` แคช 1 วิ, `rest_on(loose: true)`: |lx| ≤ 503 และอยู่บนเส้นไกด์ (y = ตำแหน่งตามแบบ ±3) หรือบนเหล็ก) ·
  **บทเรียน: อย่าพึ่ง instance_path อย่างเดียว – ภาพผู้ใช้ปลายท่ออยู่หน้าซัพพอร์ต = คลิกบนเส้นไกด์**
- **Steel Supports 2.0.8** (ภาพ D กรอบแดงที่มุมในล่าง: "เปลี่ยนจุดวางซัพพอร์ตใช้ล็อกเป็นตรงนี้แทน รอบก่อนทักผิด"): คลิกหน้าเสา
  = ระดับท้องท่อ (บนเหล็กรับท่อ: บนแขน A/B, บนคานล่าง C/D) แทนบนสุดของซัพพอร์ต (2.0.2) · `Std.top` ลบ, `Placer.from_face`
  origin = จุดคลิก · PlaceTool วาด ✕ ที่มุมใน (`lock_point` = origin + y·`Std.bearing[0]`) · ไฟล์เก่าไม่กระทบ (origin เก็บเป็นระดับรับท่ออยู่แล้ว)
- **Steel Supports 2.1.0 – แบบ E, E2, F** (แบบ CAD ไม่มีตัวเลข): **E** trapeze แขวนท่อกลม – ผู้ใช้ตอบ "ไม่รู้" เรื่องขนาด/rod →
  วัดจากรูป (คานล่าง C100 → ท่อซ้าย 6" พอดี): คาน 800, rod 2 เส้นที่ 50/750, ท่อตามแบบ 230 (6") / 565 (4" ฉนวน 50), หัวบนตัวยึด C
  เพลทพับ 6 มม. + U-bolt คร่อมท่อกลม (เหมือนรูป), rod ตามแรง (`Hardware.size_for`) · 2 ชั้น "ห่างเท่า C" = 420 (หลังคาน–หลังคาน) ·
  `Std.hanger_geo` (struct `chord` {z, r}, `gap`), `levels`, `level_of`, `fit_hanger`, `hanger`, `clip` · วางจากท่อ
  (`Placer.from_pipe_hanger`: `Probe.above` เข้าแกนท่อกลมเอง, `stacks` แบ่งชั้นท่อ → 2 ชั้นอัตโนมัติ, `window` เลื่อนคานให้ท่ออยู่ระหว่าง
  rod, `rods_hung` ตรวจท่อกลมอยู่เหนือ rod) หรือคลิกท่อกลม (`Generic.cylinder`) แล้วพิมพ์ระยะลง/คลิกระดับ (`from_chord`) ·
  **F** (ผู้ใช้: ท่อเลี้ยวให้ขนานโครงทรัส ใช้แฮงเกอร์ยึดทรัส, ระยะอ้างอิงจาก A–D): ตัวรับ U มีปีก + U-bolt บนท่อกลม, เกลียวเร่ง
  (MSS 13), rod 1 เส้น (แรง ≥ MSS SP-69 ตามขนาดท่อ), แคลมป์ 2 สลัก (MSS 4) `Std.strap` (แถบพับ), `cradle`, `pipe_clamp`,
  `turnbuckle`; `Probe.over` (ท่อกลมตามแนวท่อ) / `Probe.above` (ขวางท่อ); แคลมป์ตามท่อจริง rod เอียง > 4° แจ้ง; วางตามแนวท่อ
  (`Commands.along`: `Link.support_points`) · ท่อกลมที่วาดด้วย Plant Piping → ใช้เป็นท่อกลมได้ (คลิก + พิมพ์) · PlaceTool:
  `Std.hung?` สองขั้น (`@cand` → `@chord` → VCB) · เลขที่ E2 นับรวม E (`series`)
- **Steel Supports 2.2.0 – แบบ G** ("อยากได้เหล็กฉาก + แฮงเกอร์", ร่าง L ข้างคาน + rod ลงท่อ): `TYPES['G']` form `:rod` + `mount: :angle`
  (ใช้ `rod_hanger` ของ F: rod/เกลียวเร่ง/แคลมป์; หัวบน `angle_mount`: ขายึด + แขน เหล็กฉาก L50–L100 ตัวเล็กสุดที่ผ่านแรงดัด/แอ่น L/180/พุก,
  พุก 2 ตัว `D.anchor_size`) · struct `mount` {z, face} · `Placer.from_pipe_angle` (สแกนรังสีขวางท่อทีละ 25 มม. หาผิวที่ขายึดวางได้ทั้งท่อน,
  กึ่งกลางเสาแคบ), `from_face_angle` (จุดล็อก = หลังแขนที่ผิว) · `Commands.along` รองรับ G · เทสต์: teardown คืนค่า Plant Piping
  (test เก่าตั้ง `support_group_mm` 0 ทำให้ test trapeze ของ Plant Piping พังตามลำดับสุ่ม)
- **Steel Supports 2.2.1** ("ปรับแล้วไม่ได้ใส่จุดสแนปที่ปลายเส้นมาให้"): เส้นไกด์มีแต่จุดกลาง → `Builder.guides` ใส่ cpoint ที่ x = 0, ±`GUIDE`
  (500) ทุกเส้น + `guides_v` = 2; refit เทียบ `guides_v` → ซัพพอร์ตเก่าสร้างใหม่ครั้งเดียว (ปุ่มปรับตามท่อ) · ปลายเส้นอยู่ในระยะ rest
  (|lx| ≤ 503) ท่อที่เริ่มจากปลายเส้นจึงวางบนเหล็ก
- **Steel Supports 2.3.0 – C, D แบบใหม่** ("ซัพพอตจะอยู่ท่านี้แล้ว อัพเดต C D", แบบ CAD มีมิติ): โครงเดิม 0.87×0.52 พุก 1/2"×3 ·
  6" ที่ 0.29 (0.19 จากด้านในเสาโครง), สตีม 2"+ฉนวน 25 ที่ 0.65 (0.12 จากด้านในเสาหน้า) บน shoe + ไกด์ L50 ×2, ลม 2" แขวนใต้คานบน
  ที่ 0.50 (วัดจากรูป) · มิติ 0.32 ในแบบไม่ตรง (0.19+0.12 ใน 0.67 = 0.36 ระหว่างศูนย์; เส้น 0.32 เริ่มเยื้อง 0.04) – ใช้ 0.19/0.12,
  0.25 อ่านไม่ออก (ไม่ใช้) · `TYPES` C/D: `pipes` (`shoe`/`ins`), `hung`; C `top` คงไว้ `nominal: false` (ท่อบนโครงจากแบบ 2.0) ·
  `Std.under`, `hangs?` (ผิวบนท่อภายใน `HANG` 30 ใต้คานบน), `shoe?` (`hot` จาก Plant Piping / `shoe`), `hung_u_bolt`, `pipe_shoe`
  (`SHOE` h 50), `rest_of`, rest: `hang` + `place`→`seat`/`settle` (สตีม: rest z 50 bare, แขวน: z = ใต้คาน − ท่อ) ·
  **ระวัง: `Std.hung?(t)` มีอยู่แล้ว (E/F) – ตั้งชื่อใหม่ซ้ำทำให้ทับ**
- **Steel Supports 2.4.0 – C/D แขวนท่อกลม (Iso wall)** ("ผนัง Iso wall ลูกค้าห้ามเจาะ/ยึด ใช้ Pipe Shoe ยึดซัพพอต C D ตามรูป",
  ร่าง: โครงห้อยจากท่อกลมที่ข้ามเหนือผนัง 2 จุด + รูปแคลมป์บนเสาปรับระดับ; "ให้แยกจาก C D อันเดิม กลัวสแนปมั่ว"):
  แบบแยก `TYPES['CH']`/`['DH']` (`hang: true`, `bolts: []`, series CH/DH – ทำเป็นสวิตช์ก่อนแล้วเปลี่ยน ไม่ได้ส่ง) ·
  `Placer.hang?(t)`/`hang_frame` (Probe.above เหนือคานบนที่กึ่งกลางโครง, เลื่อนตามแนวท่อเข้าแกน, ห่างผนัง `ISO_GAP` 20, รังสีตรวจท่อกลมถึง shoe) ·
  struct `hang` {z, r} · `Std.hang_geo`, `frame_shoes` (ไม่มีพุก, คานบนรับแรงจากเสาโครงถึง shoe 2 จุดที่ `PSHOE[:at]` 150, สลักฐาน 1/2" ×2),
  `chord_shoe` (แคลมป์ 2 สลักรอบท่อกลมในระนาบ x–z: `strap` + `turned`, ปลอก + เสาแบน, ฐานบนปีกคานบน)
- **Steel Supports 2.4.1 – shoe สตีมเป็นเหล็กฉาก 3" + เช็กท่อเข้าโครง** (ผู้ใช้: ฉนวนจริง 2 ชั้น ชั้นละ 2" ท่อเหล็กดำ,
  ช่องในโครง 31.83 × 67 ซม., "เหล็กฉาก 3 นิ้ว 75 mm + เส้นผ่านศูนย์กลาง 20 เซนนิดๆ"): `SHOE` {h 75, key L75, len 200, bar 10×30×100, gap 3} ·
  `pipe_shoe` = `Steel.angle` ขาตั้งกึ่งกลางใต้ท่อ (heel y + t/2, ขานอนไป −y) ตัดถึงท่อเปล่า/แผ่นรองถ้าสูงกว่า, ไกด์เหล็กแบน (bom plate key `guide`) ·
  `on_shoe?` (ท่อเปล่าสูงพอให้ขาตัดสั้นสุด t+r1+r2) · `shoe_span` (ขานอน + ไกด์ ต้องอยู่ระหว่างเสา) · สตีมในแบบ ฉนวน 70 (rest [650, 75]) ·
  `clashes` (ฉนวนจมใต้ shoe, `frame_hits` ชนเสาหลัง/หน้า/คานบน, ท่อชนกัน > 1 มม.) note มีคำว่า "ชน"/"ฉนวน" · ท่อเดิมที่ระดับ 50 ยังได้ shoe (ขาตัด 50)
- **Steel Supports 2.4.2 – "มันไม่จับท้องฉนวน"** (ภาพ: ท่อสตีมวาดจากเส้นไกด์ ศูนย์ท่ออยู่บนเส้น ฉนวนจมในเหล็ก):
  (1) `Std.rest` ไม่รู้จักเส้นไกด์ของสตีม (z = `SHOE[:h]`, ไม่ใช่ระดับเหล็ก) → nil → Plant Piping ใช้จุดดิบเป็นศูนย์ท่อ –
  เพิ่ม branch `guide` (= คลิกคานล่าง) · (2) ข้อเสนอ 2.4.1 ที่ผู้ใช้ตกลง = "เหล็กฉาก 7.5 + ท่อ 20 = 27.5" คือ **ท้องฉนวนวางบน shoe**
  แต่ทำเป็นท่อเปล่าบน shoe – แก้: `settle` bare false, `nominal` z = 75 + r, `rest_of` = ท้องฉนวน, `pipe_shoe` ขาถึงท้องฉนวน ·
  `shoe_place?` (ท่อมีฉนวนห่างที่สตีม ≤ 25: ขึ้น shoe แม้ไม่ใช่บริการร้อน, ไม่ `hangs?`) · `clashes`: ท้องฉนวนต่ำกว่า 75 → "ยกท่อขึ้น N มม."
  (shoe คง 75 ตามแบบ) แทนข้อความ "ฉนวนหนากว่า shoe" · เทสต์ `test_steam_drawn_from_its_guide_line` (guide snap ไม่มี path)
- **Plant Piping 1.16.5 – ฉนวนข้องอ** ("เขาไม่หุ้มตรงข้องอหรอ", 4" HW + ฉนวน 100: r 157 > R 152 ของ LR): เดิม `render_elbow`
  ข้ามเมื่อ r_ins ≥ 0.95R (ใส่ `extras` type insulation แทน = BOM อย่างเดียว) · ใหม่ `Mesh.bend` → `bend_filled` เมื่อ ro > R − `FILL` (2):
  หน้าตัดตัดที่แกนโค้ง (v ≥ 0, จุดใกล้แกน < 2 มม. ลงแกน, แทรกมุมจุดตัดวงกลม–แกน, รูในมุมเดียวกัน) = ด้านในโค้งเต็มถึงแกน solid ปิด ·
  ฉนวนบางกว่าเดิม = รูปเดิมทุกจุด · **ไฟล์เก่าไม่ต้องวาดใหม่:** `Migrate.model` (เปิดไฟล์/โหลดปลั๊กอิน) วาดใหม่เฉพาะท่อที่ `extras` มี insulation
  (`bare_elbows?`, res `insulated`) – กลุ่มท่อเดิม (pid เดิม ซัพพอร์ตยังเชื่อม) · ไม่ได้เปลี่ยน DataFormat
- **Steel Supports 2.5.0 – C ใหญ่ + shoe คู่** ("ทำซัพพอตเพิ่ม เอาแบบ C แต่ขยายใส่ท่อสตีม 4 นิ้วหุ้มฉนวน เผื่ออีกหน่อยเพราะท่อขยาย อย่าใหญ่เวอร์
  พื้นที่จำกัด อย่าทำใส่แบบ C" + "เหล็กฉาก 3 นิ้วต้องเสริม 2 ข้าง"): `TYPES['CL']` (หลัง D, series CL) 970 × 640, สตีม 4" + 100 ที่ 660 –
  ระยะเว้น ~50 รอบฉนวน (เสาหน้า/คานบน/ท่อลม), พุก 1/2" ×3 ที่ 80/320/560, C100 ผ่าน (ดัด 13/147 MPa, พุก 0.51) · `pipe_shoe` = L75 ×2
  หลังชนกันที่ y (ขาตั้งรวม 12 กลางท่อ, ขานอน ±75), `shoe_span` ±(75 + 3 + 10) · ใช้กับ C/D/CH/DH ด้วย · ไอคอน cl, การ์ด "C ใหญ่", Tab: D → CL → CH
- **Plant Piping 1.17.0 + Steel Supports 2.5.1 – ฉนวนตาม BOQ 1-1/2" และ "ติดตั้งแล้วปรับเอง"** (BOQ: FIBERGLASS PIPE INSULATION
  1-1/2" 64 kg/m³ ทุกขนาด – ที่ผ่านมาผู้ใช้เข้าใจว่า 2" × 2 ชั้น ตั้ง 100; ระวัง: ผู้ใช้คิดขนาดรวมเป็น "4 + 1-1/2"" – ต้องบวกฉนวน 2 ข้าง
  และ OD จริง 4.5"): `Settings::SPEC_MM` 38.1, `two_layers?` (100/101.6) · บริการ HW/HWR/STM/CON เริ่ม 38.1 · ค่าที่บันทึก 100 → 38.1 ครั้งเดียว
  (pref `ins_spec`) · หน้าตั้งค่า: `insinfo` "หุ้มแล้วโต = OD + ฉนวน × 2" + datalist นิ้ว · `Migrate.respec_runs`: ไฟล์ก่อน 1.17 (ไม่มี model
  attr `ins_spec`; `Builder.render` ตั้งให้) ถามครั้งเดียว (MB_YESNO) → ฉนวน 38.1 + เลื่อนลงเท่าที่บางลง (`RunEdit.move_points` ทุกจุด,
  ปลายบนของแขวน `target` คงเดิม) ยกเว้นท่อที่ต่อกับท่ออื่น (`tied?`) → `notify_changed` ให้ Steel ปรับ · `RunEditor.store` แยกจาก apply ·
  Steel: **บั๊ก** refit เห็นท่อเหมือนเดิม → :same ซัพพอร์ตเก่าไม่เคยได้ L75/⊥ (2.4.1/2.5.0 บอกผู้ใช้ผิดว่ากดปรับตามท่อแล้วได้) →
  `Builder::REV` (3) stamp `rev` + เงื่อนไขใน same · `refit_stale` + `OpenObserver` (เปิดไฟล์/โหลด) · สตีมในแบบ C/D/CH/DH ฉนวน 38.1
- **Plant Piping 1.17.1 – จุดที่สแนปเองถูกย้ายไปท่อข้าง ๆ** (ภาพ: Endpoint ของเส้นผู้ใช้ข้างท่อ 4" → ✕ ส้ม = `@hover` tee บนท่อนั้น;
  "จะวาดที่จุดนี้ แต่ทำไมมันไปสแนปที่จุดกากบาท"): `own_snap?` (vertex / dof 0, path ไม่มีของ PP และไม่มีซัพพอร์ต `SUPPORT_DICTS`) →
  `link_at` รับเฉพาะ link ที่จุดนั้นเอง (≤ 2 มม.: ปลายท่อ/แนวศูนย์) ทั้งเริ่มและจบท่อ · `support_rest` ของจุดตัวเองยกขึ้นได้แต่ไม่ย้ายแนวราบ (> 1 มม. = ไม่ใช้) ·
  เคอร์เซอร์อิสระ (ไม่สแนป) ยังต่อ tee/ปลายท่อเหมือนเดิม · ระหว่างนั้นผู้ใช้แจ้ง "กดไอคอนอื่นไม่ได้นอกจาก C" – ตรวจ rbz จริง: กดได้ทั้ง 11 แบบ,
  การ์ดครบ, refit-on-open ทุกแบบผ่าน (เพิ่มเทสต์) – น่าจะติดตั้งทับตอนเปิดโปรแกรม; Ruby Console ของผู้ใช้ไม่มี error (เขาพิมพ์ A ลงช่องคำสั่ง)
- **Steel Supports 2.5.2 – ท่อกลางโครงแขวนจากคานบน** (ภาพ: ท่อชมพู (ลม) ผ่านโครงที่ระดับกลาง มีแผ่นรองสูง ~0.2 จากคานล่าง –
  กฎเดิม packer ≤ `RISE` 300; "ดูตรงท่อชมพู"): `PACK` 50, `drops?` (โครง, ไม่ `hangs?`, ไม่ใช่ที่สตีม, ท้องท่อ > PACK, ผิวบน < ใต้คาน − HANG) ·
  `from_top?` = hangs? || drops? (level_of → ใต้คานบน: ที่ของท่อลมถูกนับว่ามีท่อแล้ว, คานบนรับโหลด) · `rod_from_top` = `pipe_clamp` + เหล็กเส้น
  ทะลุปีกล่างคานบน น็อต 2 ข้าง (ขนาดตามโหลด ≥ `min_rod`) · ช่องเหนือท่อ < `clamp_ear` + 25 → `hung_u_bolt` + แผ่นรอง · `Builder::REV` 4
  (ซัพพอร์ตเดิมสร้างใหม่เองตอนเปิดไฟล์)
- **Plant Piping 1.18.0 – แท็กเอง** (ผู้ใช้: "รายการเลือกท่อเยอะเกิน…เหลือแค่ GSP PVC HDPE" แล้วแก้เอง "ชื่อท่อน้ำเย็น ร้อน ยังคงอยู่
  แต่อยากให้แยก tag ให้เลยเวลาวาดท่อ" – **ไม่ได้ตัดรายการระบบ/วัสดุ**; ผู้ใช้ไม่อยากตอบคำถามหลายข้อ – AskUserQuestion ถูกปฏิเสธ):
  settings `tag` (sanitize: ตัด control, strip, ≤ 40) · `context` tag = `H.tag(model, tag)` (โฟลเดอร์ Plant Piping) หรือ `service_tag` เมื่อว่าง ·
  ชื่อท่อเหมือนเดิม · `Builder.retag` + `Commands.retag_selection` (ปุ่มในหน้าตั้งค่า, คำสั่ง `retag`) · rebuild ไม่ยุ่ง tag (ไม่อยู่ใน
  `settings_for_rebuild`) · payload `tags` = แท็กในโมเดล ยกเว้น PP-…/Layer0/ของ Steel · readout แสดงแท็ก · stub `Layers` เป็น Enumerable
- **Plant Piping 1.19.0 – แท็กแบบกดเพิ่ม/เลือก + จำชุดท่อ + ดูดค่าท่อ** ("ท่อมีหลายแบบ ต้องเปลี่ยนไปเปลี่ยนมา…ควรเป็นแบบกดเพิ่ม
  แล้วมาเลือกใช้"): `Settings::PRESET_KEYS` (service catalog rating insulation_mm pipe_color hdpe_joint – ไม่มี size), `preset` /
  `use_preset` / `sanitize_presets`, `H.load_presets`/`save_presets` (pref `presets_b64`), dialog payload `presets` + callback `presets` ·
  UI: select `tagsel` (ตามระบบ / แท็กของผู้ใช้ / แท็กในโมเดล) + `newtag` + เพิ่ม / **จำค่า** (เปิดเมื่อค่าต่างจากที่จำ) / ลบ · **ไม่จำอัตโนมัติ**
  (ลองแล้ว: ตั้งค่าท่อใหม่ก่อนกดเพิ่มจะทับแท็กที่เลือกอยู่) · `MatchPipeTool` (ใน color_pick_tool.rb; `KEYS` = PRESET_KEYS + size tag →
  settings แล้วเปิด PipeTool) · คำสั่ง `match` (แถบเครื่องมือ ไอคอน match, เมนู, ปุ่มในหน้าตั้งค่า) · คลิกขวาท่อ 1 แนว "วาดท่อแบบนี้"
- **Plant Piping 1.20.0 – เส้นดราฟ ↔ โมเดลท่อ** (ภาพ isometric; "วาดท่อเลย…ประมวลผล 1 วันไม่เสร็จ…ควรวาดเส้นท่อไปก่อนแล้วกด
  แปลงกลับไปกลับมาได้"): settings `draft` · `render` เมื่อ `ctx[:draft]` (ตั้งใน `context`): `render_draft` (แท่ง 6 เหลี่ยม r `DRAFT_R` 12
  ต่อ cl segment = `draft_pipe` + `draft_node` ที่มุม + ป้าย `draft_label` บน TAG_LABELS) แทน Network/branch tee/join/hanger/centerline ·
  `place_valve` → `draft_valve` (หูกระต่าย, attrs วาล์วครบ) · end part → `draft_end_part` · `drawn_pieces` นับ draft_pipe (ลบเส้น = ตัด cl) ·
  Picker.nearest_pipe / SupportBuilder.crossing_pipes / clash_items รู้จัก draft_pipe · `Builder.set_draft` + `Commands.set_draft(on)`
  (เลือก หรือทั้งหมด + ยืนยัน) · ปุ่มแถบ to_draft / to_model, คลิกขวา, หน้าตั้งค่า (checkbox + 2 ปุ่ม) · BOM แจ้งแนวที่ยังเป็นดราฟ
- **Plant Piping 1.20.1 – ดราฟแบบ isometric** (ผู้ใช้: แท่งสี "ดูไม่มืออาชีพ ดูไม่เป็นวิศวกร" + ภาพ iso ที่อยากได้): `render_draft(ctx, cl, segs)` =
  edge 1 เส้น/ช่วงใน group `draft_pipe` (material สีท่อ – โชว์เมื่อ style สีขอบตาม material) · `draft_welds` (Network.solve บน segs → จุดที่
  ปลายข้องอ/แขนสามทาง + จุดออกของท่อแยก, ทรงกลม `H.ink`) · `draft_dims` (`add_dimension_linear` ห่าง `ISO_DIM` 250 + ข้อความ EL±z ที่ปลายเปิด/
  ปลาย riser, แท็ก `TAG_DIMS` PP-Dimensions) · `draft_valve` สัญลักษณ์เป็นเส้นในระนาบ `iso_up` (gate/globe จุด/ball วง/butterfly/check/
  strainer/prv/flange + ก้าน + หน้าแปลนคู่ถ้า :flanged) · `draft_reducer` (สี่เหลี่ยมคางหมูที่ join) · Migrate: ดราฟแบบแท่ง (`draft_node`) วาดใหม่ ·
  stub: Text เก็บ text/point, `add_dimension_linear` → DimensionLinear
- **Plant Piping 1.20.2 – เลขลายตา** (ภาพ: EL+6930 ซ้อน 3 อัน, มิติ "0.5 m/2.0 m"): `iso_dim_style` (dim.text = มม. เต็ม, has_aligned_text,
  ALIGNED_TEXT_ABOVE – มี respond_to? กัน) · EL ซ้ำระดับเดียวกันภายใน `EL_NEAR` 1500 ไม่ใส่ (riser ก่อน ปลายเปิดทีหลัง) · `DRAFT_REV` 2 stamp
  `draft_rev` บนแนว → `Migrate.stale_draft?` วาดดราฟเก่าใหม่ตอนเปิดไฟล์ · ข้อความ/มิติ SketchUp ขนาดคงที่บนจอ – แนะนำผู้ใช้ตั้ง Model Info
  (ขนาดตัวอักษร, Hide when foreshortened, หน่วย มม.), ซ่อนแท็ก PP-Dimensions ตอนซูมออก, มุม Iso + Parallel Projection
- **Plant Piping 1.21.0 – ไฟล์เบา** (ผู้ใช้: "ปลั๊กอินค่อนข้างหนัก ส่วนใหญ่คือท่อ…ไม่เอาระบบละ เหลือ PVC HDPE GSP"): ท่อตรง/ฉนวน =
  Component ร่วมต่อขนาด (`Builder#straight_instance`, ยาว `BASE_LEN` 1000 ตามแกน Z แล้ว scale Z = ความยาวตัด; attr `base_len`) –
  ทดสอบ 40 ท่อน GSP: mesh 2,560 → 64 polygon · `end_center` ของท่อตรงย้ายมาอยู่ในแนวท่อ (ข้างท่อ) · `RunEditor.placed_ends` อ่านปลายท่อผ่าน
  transformation ของ component (ยืด Scale/Push-Pull อ่านกลับได้เหมือนเดิม) · `AutoSync.unique_open_pipe` = เข้าแก้ท่อที่ใช้ร่วม → close_active,
  make_unique, เปิดกลับ · `Migrate.offer_light` ถามครั้งเดียวตอนเปิดไฟล์เก่า (ท่อเป็น group) → render ใหม่ทั้งไฟล์ (model key `light_pipes`) ·
  `Picker.run_data` แคชข้อมูลแนวท่อ (cl/drawn/od/smooth เป็น stamp) – เดิมทุก mouse move อ่าน JSON ทุกท่อ · UI: ซ่อนรายการระบบ → checkbox
  *ท่อระบาย* (SAN/CW), ชนิดท่อเหลือ `Catalog::SHOWN` (PVC_TIS17, PVCS40, HDPE, HDPEC, GSP; ชนิดอื่นของไฟล์เก่ายังแสดงเมื่อเลือกอยู่),
  คลังซ่อน cs_sw/cs_bw · แก้บั๊ก `[hidden]` ของ label (แถว "ข้อต่อ HDPE" โชว์กับ PVC) · stub: ComponentInstance ไม่มี `entities` (เหมือน SU จริง),
  มี `make_unique` · **ยังไม่ได้ทำ**: rebuild เฉพาะช่วงที่เพิ่ม (ยังลบ/สร้างทั้งแนว แต่ตอนนี้แค่วาง instance จึงเร็วขึ้นมาก), ซัพพอร์ตยังเป็น group ต่อชิ้น
- **Plant Piping 1.21.1 – ท้องท่อ (BOP) ใช้ได้จริง** (ผู้ใช้: "ตรงระบุจับที่เซนเตอร์หรือท้องท่อ ในส่วนท้องท่อใช้จริงไม่ได้"):
  เดิม `bop_offset?` ยกเฉพาะคลิกกลางผิว (face + DOF 2) → สแนปมุม/ขอบคาน (ที่ใช้จริง) ไม่ยก ท่อทะลุคาน · ตอนนี้ยกเมื่อสแนป geometry จริง
  (vertex / edge / face) ที่ไม่ใช่ท่อของเรา, ยก od/2 + ฉนวน (`bop_lift`, ใต้ฉนวนวางบนเหล็ก เหมือน support_rest) · เส้นอนุมานจากจุดก่อน (แกน/ขนาน
  ไม่มี geometry) ไม่ยก กันขั้นบันได · readout แสดง "ท้องท่อ (CL +xx)" · เทสต์ใน test_pipe_tool (stub InputPoint.next_edge)
- **Plant Piping 1.21.2 – ท้องท่อ (BOP) ครบทุกจุด** (ผู้ใช้: "ท้องท่อใช้ไม่ได้จริงจ้า แก้ให้ครบทุกอันอย่าแก้อันเดียว"):
  1.21.1 ยังพังใน SU จริง: ยกเมื่อ `ip.face` ไม่ว่าง แต่ SU รายงานผิวใต้เคอร์เซอร์แม้จุดอนุมานลอยตามแกนจากจุดก่อน → ยกซ้ำเป็นขั้นบันได;
  เส้นไกด์/พื้นว่างไม่ยก; ผนัง/เสาแนวดิ่งถูกยก; แปลงเส้น/ยืดท่อ/เปลี่ยนขนาดไม่สน BOP · ใหม่: `su/bop_pick.rb` (`BopPick`) ตรวจด้วยเรขาคณิตว่าตำแหน่ง
  **อยู่บน** vertex / edge ไม่ดิ่ง / face ไม่ดิ่ง (ในขอบเขต, Newell normal) / ConstructionLine ไม่ดิ่ง / ConstructionPoint / พื้น z=0 (ไม่มีอะไรใต้เคอร์เซอร์)
  ลองทุก transform (identity – เปิดแก้กรุ๊ป SU ให้พิกัดโลก, `ip.transformation`, ผลคูณ instance_path ทุก suffix, PickHelper `transformation_at`, × edit_transform)
  ผู้สมัครจาก ip (vertex/edge/face/path.last) + PickHelper ใต้เคอร์เซอร์ · path ผ่านชิ้นของเรา = ไม่ยก · ยก `BopPick.lift` = od/2 + ฉนวน
  · PipeTool: `@picks` ทุก mouse move (เฉพาะ BOP), `link_at` จุดที่ยกต่อท่อได้เฉพาะ ≤ 2 มม. (ไม่แตกสามทางจากท่อข้างๆบนราง), `@bop` ปิดเมื่อ
  45°/แกน/ความลาดทำให้ z ไม่ตรงจุดที่ชี้ (readout ไม่โกหก), readout ก่อนคลิกบอก "ชี้ผิว/ขอบ/มุมคาน หรือพื้น" · Commands.convert_selection ยกทุกจุด dz
  · StretchTool `bop` ยกตาม od/ฉนวนของแนวนั้น · Builder.rebuild → `keep_underside` (run settings `elevation_ref` = bop) เลื่อนทั้งแนวด้วย
  `RunEditor.lift!` (ไม่ทำเมื่อ `Migrate.tied?` → คำเตือน) · หน้าตั้งค่า `#bopinfo` · เทสต์ `test/test_bop.rb` 17 ตัว (บน 1.21.1 ล้ม 12) ทุก `Catalog::SHOWN`
  × ฉนวน 0/38.1 · stub: `Face.with(pts)` + `outer_loop`, `ConstructionLine`, `IDNO`
- **Plant Piping 1.21.3 – เปลี่ยนขนาดต่อจากท่อเดิมในโหมดท้องท่อ** (ผู้ใช้ส่งรูปท่อหักขึ้นลงตรงรอยต่อ: "ทำไมเป็นงั้นแค่เปลี่ยนขนาดท่อ"):
  จุดต่อ (link) อยู่ที่ศูนย์กลางท่อเดิม แต่จุดถัดไปบนคานถูกยกตามขนาดใหม่ → ต่างกัน Δ = lift ใหม่ − lift เดิม ไม่กี่ซม. → ท่อเอียงสั้นๆ / snap45 riser
  (|Δz| > h) → ข้องอ 2 ตัวซ้อน, หรือ A ได้ข้องอ 0.8° (finish_with_reducer เห็นว่า "เลี้ยว") · แก้: `PipeTool#bop_start` – เริ่มจาก tee = `@bop_base`
  (lift ท่อหลัก, สามทางระดับตามท่อหลัก); reduce/node_reduce = จุดเริ่มยก Δ · `eccentric_rise` ใน finish_with_reducer (ใช้ `@start_link[:point]` เป็นฐาน
  ทั้งกรณีเริ่มจากปลายและวาดไปจบที่ปลาย-กลับทิศ) → join `main_off` (+ `eccentric: fob`), ท่อใหม่เริ่มที่ฐาน+Δ · ขึ้น/ลงดิ่งทันที = concentric ·
  `level_to_end_link` – วาดบนคานไปจบข้าง/ข้อต่อท่อขนาดอื่น (ไม่มี start link) ทั้งเส้นเลื่อนมาระดับท่อนั้น · `Builder.join_main_point`,
  `render_join` เยื้องด้วย `Parts.eccentric` (เฉือนหน้าตัดตาม x: ≤ len/3 เลื่อนเต็ม, ≥ 2len/3 ไม่เลื่อน – หน้าตัดยังกลม) ชื่อ definition มี `| ecc y,z`,
  kind Eccentric Reducer/Expander · RunEditor.branch_warnings ใช้ join_main_point · เทสต์ใหม่ 5 ตัวใน test_bop (บน 1.21.2 ล้ม 4)
- **Plant Piping 1.21.4 – ท่อในกลุ่มอื่น** (ผู้ใช้: "รู้แล้วว่าทำไม เพราะมันอยู่คนละกลุ่มกัน แย่จัด" – รูปท่อหักขึ้นลงของ 1.21.3 มาจากท่อคนละกลุ่ม):
  `H.active_runs` เดิมเห็นแค่ run ใน `model.active_entities` → Picker (nearest_pipe/run_node/run_end), support_builder, API (Steel Supports)
  มองไม่เห็นท่อในกลุ่มอื่น → ไม่ต่อ tee/ต่อปลาย/Center · ตอนนี้ `active_runs` = `context_runs` (เดิม) + `nested_runs` ทุกกลุ่ม/คอมโพเนนต์ในบริบทที่เปิด
  (edit_transform × …) + นอกบริบท (จาก root, ข้าม `active_path.last`) · ข้ามชิ้นของเรา/ซัพพอร์ต (`container?`), ซ่อน (`hidden?` / แท็กปิด),
  memo ต่อ definition, uniq ด้วย `t.to_a` (คอมโพเนนต์หลายชุด = หลายรายการ) · cache 0.5 s คีย์ = model, active_path, `runs_changed!` (create_run),
  ขนาด root entities · `RunEditor.sync_context` ใช้ `context_runs` (ไม่ sync ทั้งโมเดลทุกครั้งที่เปิดเครื่องมือ) · stub: `Transformation#to_a` ·
  เทสต์ `test/test_groups.rb` 9 ตัว (บนโค้ดเก่าล้ม 8) · walk 400 กลุ่ม×120 เส้น + 30 ท่อ ≈ 8 ms
- **ส่งไฟล์ .rbz ให้ผู้ใช้ด้วย SendUserFile ทุกครั้งที่ออกเวอร์ชัน** (ผู้ใช้หาไฟล์ใน repo ไม่เจอ)

## ข้อจำกัด / งานที่อาจทำต่อ
- **[ล่าสุด 1.12.0 – ยังไม่ได้ยืนยันใน SketchUp จริง]** แขนเกาะข้างเสา: ผู้ใช้ลองแล้วรู้สึก "เริ่มมั่ว" – ตรวจในโปรแกรมจริงก่อน:
  คลิกแล้ววางได้ไหม / ได้ข้อความ error อะไร · เส้นประนำทางของ Support tool ชี้ขึ้นเสมอสำหรับชนิด :side (ควรชี้ไปทางเสา/ผนัง) ·
  ผู้ใช้ตั้ง "รวมท่อข้างเคียง" = 1200 mm
- ผู้ใช้ถามว่าซัพพอร์ตร่วมแยกจากท่อทำไม (ตอบแล้ว: ซัพพอร์ตท่อเดียวอยู่ในกลุ่มท่อ, ซัพพอร์ตร่วมเป็นกลุ่มแยก) – เสนอรวมเป็นกลุ่ม
  "PP Supports" หรือผูกกับท่อที่คลิก ยังไม่ได้ตัดสินใจ
- **[ผู้ใช้สั่งไว้ – ทำในรอบหน้า]** ซัพพอร์ตร่วม: ท่อที่วางบนแผ่นรอง (packer) ขาเหล็กยู (U-bolt) ยังจบที่ใต้ท่อ
  ไม่ลงถึงคาน → ต้องให้ขา U-bolt ทะลุแผ่นรองลงไปยึดที่คาน/แขน (Supports.trapeze/hframe/bracket: down_to = z_top
  ไม่ใช่ z − r) และตรวจกับ Trapeze ด้วย
- เริ่มจากปลายท่อแนวหนึ่งแล้วจบที่ข้องอของอีกแนว → ยังไม่รวมเป็นสามทาง (ให้เริ่มวาดที่ข้องอแทน)
- เสนอไว้: ข้อลดเยื้องศูนย์ (FOT ด้านดูดปั๊ม / FOB ท่อบนแร็ก, ไอน้ำ) + เตือนท่อระบายที่ลดขนาดตามทิศการไหล
- ยังไม่ได้ทดสอบใน SketchUp จริง (ทดสอบด้วย stub + render จำลอง)

## ไฟล์อ้างอิงของผู้ใช้ (ใช้สร้างคลังใหม่)
piping (GI/เหล็ก), FITTING_PVC, Schedule_40, VALVEDATABASE, water meter, faucet, pressure_guage –
คำสั่ง: ดู README หัวข้อ "สำหรับนักพัฒนา" (`ruby tools/refs/extract.rb …` แล้ว `tools/refs/thumbs.*`)

## โครงสร้างโค้ด
`src/artk_plant_pipe/lib` (Ruby ล้วน, ทดสอบได้), `su/` (SketchUp: builder, ref_builder, ref_models,
ref_browser, pipe_tool …), `ui/` (settings.html, library.html), `test/` (minitest + su_stub), `tools/`.
- **Plant Piping 1.22.1 / Steel Supports 2.5.3 – ปุ่ม Tab ทำงานตอนปล่อยปุ่ม** (ผู้ใช้: "กด tab ไม่เห็นขึ้นมา"): SketchUp บน macOS ไม่ส่ง key-down ของ Tab ให้ tool (ส่งแค่ key-up) และ SketchUp 2026 ย้ายโฟกัสออกจากช่อง Measurements ตอนกด Tab → ทุก tool ที่ใช้ Tab (PipeTool เมนูท่อ, SupportTool, ValveTool, Steel PlaceTool) ทำงานใน `onKeyUp` และ `onKeyDown` แค่กลืน Tab (คืน true) – Windows ได้ทั้งสองครั้งแต่ทำครั้งเดียว · test `test_tab_works_on_key_up_and_only_once`
- **Plant Piping 1.22.0 – เมนูบนจอ ลากแก้ ตารางตัดท่อ** (ผู้ใช้ส่งคลิป "Pipe Generator" ของเพจ Sketchup HOME: "อยากให้ปรับปลั๊กอินเป็นแบบนี้ แต่เหลือหน้าแคทตาล็อกไว้ให้ด้วย"):
  - `lib/quick_menu.rb` (QuickMenu: layout + hit test ล้วน) + `su/hud.rb` (Hud วาด, Gizmo ลูกศรแกน) – แถบมุมซ้ายบนใน Draw Pipe
    (ชนิด·ขนาด, 45°, ท้องท่อ, ดราฟ, ตั้งค่า, คลังอุปกรณ์ = RefBrowser คงไว้, ถอดวัสดุ) + เมนูข้างจุด (Tab / ▾):
    ชนิดท่อ 8 แบบ, ขนาด, แท็ก (presets), ปลายท่อ (ฝาครอบ/ก๊อก/หน้าแปลนบอด), เสร็จ. เปลี่ยนชนิดตอนมีจุดเดียว = เริ่มใหม่ที่จุดเดิม
    (ปลายท่อขนาดอื่น → :reduce), ตอนมี ≥ 2 จุด = finish เส้นเดิมแล้ว start_run จากจุดสุดท้าย (Reducer ตรงนั้น).
    คลิกบนเมนูไม่วาด/ไม่จบเส้น (double-click ด้วย), Esc ปิดเมนูก่อน, คลิกในโมเดลปิดเมนู.
  - `Parts.cap` + `Builder::PARAM_CAP = 'pp:cap'` (end_part ที่สร้างตามท่อ) · `QuickMenu.endings(spec)`.
  - ลาก: PipeTool กดค้างบน `StretchTool#pick_point` (ปลาย/มุม/จุดแยก) แล้วขยับ ≥ 6 px (MK_LBUTTON) → ใช้ StretchTool
    (`attach/drag/release`) · กดบนลูกศร (Gizmo, เริ่มนอก node_tol) = ลากตามแกน ไม่เริ่มเส้น · ปลายท่อไม่มีลูกศรใน PipeTool.
  - `Picker.branch_point` + `RunEditor.slide_branch` (เลื่อนท่อแยกทั้งชุดตามท่อหลัก, `branch_tree`, `slide_check` ห่างข้อต่อ/ปลาย/ท่อแยกอื่น) ·
    `RunEdit.follow_moves` (ย้ายมุมตามแกน → ขาที่ตั้งฉากตามไป) · `RunEditor.remove_point` / `delete_run` (Delete / Shift+Delete / คลิกขวา `getMenu`).
  - `lib/cut_plan.rb` (best-fit decreasing, kerf 3 มม., เศษ ≥ 300 มม. ใช้ได้, ท่อยาวเกินท่อน = ท่อนเต็ม + ส่วนที่เหลือ) ·
    BOM มี 3 แท็บ (`Reports.tabs/cut_plan_html/purchase_html`), CSV ต่อท้ายตารางตัด.
  - เทสต์ใหม่: test_cut_plan (9), test_quick_menu (11), test_drag_edit (16) – รวม 400 runs เขียว. ยังไม่ได้ลองใน SketchUp จริง
    (draw2d/draw_text options, MK_LBUTTON drag, VK_DELETE ถึง tool หรือไม่ – มีคลิกขวาแทน).
