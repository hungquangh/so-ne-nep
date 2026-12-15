-- =====================================================================
-- SỔ NỀ NẾP LỚP CHỦ NHIỆM – cơ sở dữ liệu Supabase
-- Cách dùng: Supabase → SQL Editor → New query → dán toàn bộ tệp này → Run.
-- Chạy lại nhiều lần cũng không mất dữ liệu.
-- Bảo mật: mọi bảng bật RLS và không mở cho ai; trang web chỉ gọi các hàm bên dưới,
-- mỗi hàm tự kiểm tra phiên đăng nhập và vai trò (GVCN / cán bộ lớp).
-- =====================================================================

create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;

create table if not exists accounts (
  u text primary key,
  pin_hash text not null,
  name text not null,
  role text not null check (role in ('gv','cb')),
  active boolean not null default true,
  created_at timestamptz not null default now()
);
create table if not exists sessions (
  token uuid primary key default gen_random_uuid(),
  u text not null references accounts(u) on delete cascade,
  exp timestamptz not null
);
create table if not exists login_fails (
  u text primary key,
  n int not null default 0,
  last_at timestamptz not null default now()
);
create table if not exists students (
  id serial primary key,
  name text not null,
  off boolean not null default false
);
create table if not exists cats (
  id text primary key,
  g text not null,
  n text not null,
  p numeric not null,
  ord int not null default 0
);
create table if not exists settings (
  id int primary key default 1 check (id = 1),
  cfg jsonb not null
);
create table if not exists entries (
  id uuid primary key default gen_random_uuid(),
  d date not null,
  s int not null references students(id) on delete cascade,
  c text,
  n text not null,
  p numeric not null,
  note text not null default '',
  by_u text,
  by_name text,
  t timestamptz not null default now()
);
create index if not exists entries_d_idx on entries(d);

-- Nâng cấp (chạy lại an toàn): vai trò cán bộ lớp, tổ, sửa ghi nhận, nhật kí lưu vết
alter table accounts drop constraint if exists accounts_role_check;
-- Vai trò có sẵn + vai trò GVCN tự thêm (mã dạng r_xxx, tên và quyền lưu trong cài đặt)
alter table accounts add constraint accounts_role_check check (role in ('gv','cb','lt','bt','lpht','tt') or role ~ '^r_[a-z0-9_]{1,30}$');
alter table accounts add column if not exists to_no int;
alter table students add column if not exists to_no int;
alter table entries add column if not exists edited_at timestamptz;
alter table entries add column if not exists edited_by text;
create table if not exists audit (
  id bigserial primary key,
  t timestamptz not null default now(),
  u text, name text, role text,
  action text not null,
  target text, info text,
  before jsonb, after jsonb
);
create index if not exists audit_t_idx on audit (t desc);
create or replace function _audit_lock() returns trigger language plpgsql as
$$ begin
  -- chỉ hàm del_audit (GVCN) bật cờ này trong giao dịch của nó; mọi đường khác vẫn bị chặn
  if tg_op = 'DELETE' and current_setting('snn.audit_del', true) = 'on' then return old; end if;
  raise exception 'Nhật kí lưu vết không được sửa hay xoá';
end $$;
drop trigger if exists audit_lock on audit;
create trigger audit_lock before update or delete on audit for each row execute function _audit_lock();
drop trigger if exists audit_lock_tr on audit;
create trigger audit_lock_tr before truncate on audit for each statement execute function _audit_lock();

-- Nâng cấp: học sinh tự xem điểm của mình (mã học sinh + PIN)
alter table students add column if not exists code text;
alter table students add column if not exists pin_hash text;
alter table students add column if not exists hs_on boolean not null default true;
create unique index if not exists students_code_idx on students (code);
-- Thông tin cơ bản của học sinh (chỉ GVCN sửa; học sinh xem của mình): ns, gt, sdt, ph, sdtph, dc, gc
alter table students add column if not exists info jsonb not null default '{}'::jsonb;
-- Ảnh đại diện (ảnh nhỏ 128px, lưu dạng data URL) và số phiên bản để trình duyệt biết khi nào tải lại
alter table students add column if not exists photo text;
alter table students add column if not exists pv int not null default 0;
create table if not exists hs_sessions (
  token uuid primary key default gen_random_uuid(),
  sid int not null references students(id) on delete cascade,
  exp timestamptz not null
);

alter table accounts enable row level security;
alter table hs_sessions enable row level security;
alter table sessions enable row level security;
alter table login_fails enable row level security;
alter table students enable row level security;
alter table cats enable row level security;
alter table settings enable row level security;
alter table entries enable row level security;
alter table audit enable row level security;

-- Cài đặt mặc định (chỉ thêm khi chưa có)
insert into settings (id, cfg) values (1, jsonb_build_object(
  'cls','Lớp chủ nhiệm',
  'sy', case when extract(month from now() at time zone 'Asia/Ho_Chi_Minh') >= 8
             then extract(year from now() at time zone 'Asia/Ho_Chi_Minh')::int
             else extract(year from now() at time zone 'Asia/Ho_Chi_Minh')::int - 1 end,
  'base',100,'max',0,'t',jsonb_build_array(98,93,85),'hard',20,
  'hk1',jsonb_build_array(9,10,11,12),'hk2',jsonb_build_array(1,2,3,4,5),
  'days',7,'cbxem','tuan'))
on conflict (id) do nothing;

-- Quyền mặc định của từng vai trò (GVCN sửa ở thẻ Cài đặt)
update settings set cfg = cfg || jsonb_build_object('roles', '{
  "lt":  {"g":["*"], "xem":"thang", "sua":true},
  "bt":  {"g":["Điểm cộng","Trang phục","Nề nếp, kỷ luật","Ứng xử văn hóa","Hoạt động phong trào"], "xem":"tuan", "sua":false},
  "lpht":{"g":["Điểm cộng","Học tập"], "xem":"tuan", "sua":false},
  "tt":  {"g":["Chuyên cần","Trang phục","Vệ sinh","Bảo vệ tài sản chung"], "xem":"to", "sua":false},
  "cb":  {"g":["*"], "xem":"tuan", "sua":false}}'::jsonb)
 where id = 1 and not (cfg ? 'roles');

-- Danh mục theo "Quy định chấm điểm thi đua các lớp năm học 2026–2027" (các mục tính cho từng học sinh)
insert into cats (id, g, n, p, ord)
select 'M' || ord, g, n, p, ord from (values
 (1,'Điểm cộng','Điểm tốt (8, 9, 10) ghi trong sổ đầu bài',1),
 (2,'Điểm cộng','Việc làm tốt (nhặt được của rơi trả lại, báo thầy cô thói hư tật xấu…)',10),
 (3,'Điểm cộng','Hoàn thành xuất sắc nhiệm vụ trường, Đoàn giao',5),
 (4,'Điểm cộng','Hoàn thành nhiệm vụ trường, Đoàn giao',2),
 (5,'Chuyên cần','Đi muộn (học, ngoại khóa, lao động, trực tuần)',-1),
 (6,'Chuyên cần','Nghỉ ngoại khóa, lao động, trực tuần có phép',-1),
 (7,'Chuyên cần','Nghỉ ngoại khóa, lao động, trực tuần không phép',-2),
 (8,'Chuyên cần','Bỏ giờ, trốn tiết (kể cả vào lớp sau tiết 1 không lí do)',-10),
 (9,'Chuyên cần','Trèo tường, vượt rào vào ra trường',-10),
 (10,'Trang phục','Không đồng phục, không sơ vin, không đeo thẻ / đeo thẻ sai',-2),
 (11,'Trang phục','Mặc quần áo không đúng quy định',-5),
 (12,'Trang phục','Đi dép lê, đi tông',-5),
 (13,'Học tập','Mang cặp sách không đúng quy định',-3),
 (14,'Học tập','Đi học không mang cặp sách',-5),
 (15,'Học tập','Dùng tài liệu, vi phạm quy chế thi / kiểm tra',-10),
 (16,'Nề nếp, kỷ luật','Để xe sai vị trí, xếp xe không ngay ngắn',-2),
 (17,'Nề nếp, kỷ luật','Không có ghế ngồi',-2),
 (18,'Nề nếp, kỷ luật','Không cất ghế sau buổi tập trung',-2),
 (19,'Nề nếp, kỷ luật','Ra tập trung muộn',-5),
 (20,'Nề nếp, kỷ luật','Xếp hàng lộn xộn',-5),
 (21,'Nề nếp, kỷ luật','Mất trật tự trong buổi tập trung, ngoại khóa',-5),
 (22,'Nề nếp, kỷ luật','Mất trật tự, ngồi sai chỗ, chạy khỏi chỗ',-5),
 (23,'Nề nếp, kỷ luật','Trang điểm, sơn móng, xăm hình',-5),
 (24,'Nề nếp, kỷ luật','Nhuộm tóc, nam để tóc dài',-10),
 (25,'Nề nếp, kỷ luật','Hút thuốc (cả thuốc lá điện tử), chất gây nghiện',-10),
 (26,'Nề nếp, kỷ luật','Nói tục, chửi thề',-10),
 (27,'Nề nếp, kỷ luật','Dùng điện thoại, máy nghe nhạc khi chưa được phép',-10),
 (28,'Nề nếp, kỷ luật','Đi xe trong sân trường',-10),
 (29,'Nề nếp, kỷ luật','Gửi xe bên ngoài',-10),
 (30,'Nề nếp, kỷ luật','Vi phạm an toàn giao thông',-20),
 (31,'Ứng xử văn hóa','Vô lễ, chống đối thầy cô, đội thanh niên xung kích',-20),
 (32,'Ứng xử văn hóa','Bạo lực học đường, cờ bạc, trộm cắp…',-20),
 (33,'Hoạt động phong trào','Nộp bài viết chậm, muộn',-5),
 (34,'Hoạt động phong trào','Không tham gia bài thi online',-5),
 (35,'Hoạt động phong trào','Không tham gia bài viết',-10),
 (36,'Bảo vệ tài sản chung','Ngồi lên bàn, dẫm chân lên ghế, lên tường',-5),
 (37,'Bảo vệ tài sản chung','Viết, vẽ lên bàn ghế, lên tường',-10),
 (38,'Bảo vệ tài sản chung','Làm hỏng cơ sở vật chất, bồn hoa cây cảnh',-20),
 (39,'Vệ sinh','Không giặt / giặt giẻ lau bẩn, muộn',-2),
 (40,'Vệ sinh','Trực nhật bẩn, đổ rác sai nơi quy định',-5),
 (41,'Vệ sinh','Vứt rác bừa bãi, mang đồ ăn uống vào trường',-5),
 (42,'Vệ sinh','Không trực nhật (mỗi buổi, ghi cho cả tổ trực)',-10),
 (43,'Vệ sinh','Phóng uế bừa bãi',-20)
) as v(ord, g, n, p)
where not exists (select 1 from cats);


-- ---------------------------------------------------------------------
-- Xoá phiên bản cũ của các hàm đã đổi tham số
-- ---------------------------------------------------------------------
drop function if exists update_student(uuid, int, text, boolean);
drop function if exists save_account(uuid, text, text, text, boolean);
drop function if exists _students();

-- ---------------------------------------------------------------------
-- Hàm nội bộ
-- ---------------------------------------------------------------------
create or replace function _today() returns date language sql stable as
$$ select (now() at time zone 'Asia/Ho_Chi_Minh')::date $$;

create or replace function _auth(tok uuid, need_gv boolean default false) returns accounts
language plpgsql stable security definer set search_path = public, extensions as $$
declare a accounts;
begin
  select ac.* into a from sessions s join accounts ac on ac.u = s.u
   where s.token = tok and s.exp > now() and ac.active;
  if not found then raise exception 'AUTH'; end if;
  if need_gv and a.role <> 'gv' then raise exception 'Chỉ GVCN được làm việc này'; end if;
  return a;
end $$;

create or replace function _cfg() returns jsonb language sql stable security definer set search_path = public as
$$ select cfg from settings where id = 1 $$;

-- Quyền của vai trò: g = các nhóm danh mục được ghi ("*" = tất cả), xem = tuan/thang/to/khong, sua = sửa/xoá ghi nhận của người khác
create or replace function _perm(a accounts) returns jsonb language sql stable security definer set search_path = public as
$$ select case when a.role = 'gv' then '{"g":["*"],"xem":"all","sua":true}'::jsonb
               else coalesce(_cfg()->'roles'->a.role, '{"g":["*"],"xem":"tuan","sua":false}'::jsonb) end $$;

create or replace function _can_group(a accounts, grp text) returns boolean language sql stable security definer set search_path = public as
$$ select a.role = 'gv' or exists (select 1 from jsonb_array_elements_text(coalesce(_perm(a)->'g', '[]'::jsonb)) x where x = '*' or x = grp) $$;

-- Vai trò chỉ được làm việc với học sinh tổ mình (tổ trưởng, hoặc vai trò tự thêm có đánh dấu "to")
create or replace function _byto(a accounts) returns boolean language sql stable security definer set search_path = public as
$$ select coalesce((_perm(a)->>'to')::boolean, coalesce(a.role = 'tt', false)) $$;

-- Số ngày được ghi lùi của vai trò (để trống thì theo cài đặt chung)
create or replace function _rdays(a accounts) returns int language sql stable security definer set search_path = public as
$$ select greatest(0, least(60, coalesce((_perm(a)->>'days')::int, (_cfg()->>'days')::int, 7))) $$;

create or replace function _can_modify(a accounts, e entries) returns boolean language sql stable security definer set search_path = public as
$$ select a.role = 'gv'
       or (e.by_u = a.u and (e.t at time zone 'Asia/Ho_Chi_Minh')::date = _today())
       or (coalesce((_perm(a)->>'sua')::boolean, false) and e.d >= _today() - _rdays(a)
           and not exists (select 1 from accounts g where g.u = e.by_u and g.role = 'gv')) $$;

create or replace function _log(a accounts, act text, tgt text, inf text, b jsonb, af jsonb) returns void
language sql security definer set search_path = public as
$$ insert into audit (u, name, role, action, target, info, before, after) values (a.u, a.name, a.role, act, tgt, inf, b, af) $$;

create or replace function _students(a accounts default null) returns json language sql stable security definer set search_path = public as
$$ select coalesce(json_agg(case when a is null or a.role = 'gv'
            then json_build_object('id', id::text, 'name', name, 'off', off, 'to', to_no, 'code', code, 'pin', pin_hash is not null, 'hs_on', hs_on, 'info', info, 'pv', pv)
            else json_build_object('id', id::text, 'name', name, 'off', off, 'to', to_no, 'pv', pv) end order by id), '[]'::json)
     from students where a is null or not _byto(a) or to_no = a.to_no $$;

create or replace function _accounts() returns json language sql stable security definer set search_path = public as
$$ select coalesce(json_agg(json_build_object('u', u, 'name', name, 'role', role, 'to', to_no, 'on', active) order by (role = 'gv') desc, created_at), '[]'::json) from accounts $$;

create or replace function _entry_json(e entries) returns json language sql stable security definer set search_path = public as
$$ select json_build_object('id', e.id, 'd', e.d, 's', e.s::text, 'c', e.c, 'n', e.n, 'p', e.p, 'note', e.note,
     'by', coalesce(e.by_name, ''), 'byu', coalesce(e.by_u, ''), 't', (extract(epoch from e.t) * 1000)::bigint,
     'gv', exists (select 1 from accounts g where g.u = e.by_u and g.role = 'gv'), 'eb', e.edited_by, 'et', case when e.edited_at is null then null else (extract(epoch from e.edited_at) * 1000)::bigint end) $$;

create or replace function _entry_log(e entries) returns jsonb language sql stable security definer set search_path = public as
$$ select jsonb_build_object('Ngày', to_char(e.d, 'DD/MM/YYYY'), 'Học sinh', (select name from students where id = e.s), 'Nội dung', e.n, 'Điểm', e.p, 'Ghi chú', e.note, 'Người ghi', e.by_name) $$;

create or replace function _cats() returns json language sql stable security definer set search_path = public as
$$ select coalesce(json_agg(json_build_object('id', id, 'g', g, 'n', n, 'p', p) order by ord, id), '[]'::json) from cats $$;

-- ---------------------------------------------------------------------
-- Hàm trang web gọi
-- ---------------------------------------------------------------------
create or replace function needs_setup() returns boolean
language sql stable security definer set search_path = public as
$$ select not exists (select 1 from accounts) $$;

create or replace function init_gvcn(p_u text, p_pin text, p_name text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare tok uuid; uu text := lower(trim(p_u)); a accounts;
begin
  lock table accounts in exclusive mode;
  if exists (select 1 from accounts) then raise exception 'Sổ đã có tài khoản GVCN'; end if;
  if uu !~ '^[a-z0-9._-]{3,30}$' then raise exception 'Tên đăng nhập 3–30 kí tự, chỉ chữ không dấu, số, dấu chấm, gạch'; end if;
  if p_pin !~ '^[0-9]{6,8}$' then raise exception 'Mã PIN của GVCN gồm 6–8 chữ số'; end if;
  insert into accounts (u, pin_hash, name, role) values (uu, crypt(p_pin, gen_salt('bf')), coalesce(nullif(trim(p_name), ''), 'Giáo viên chủ nhiệm'), 'gv') returning * into a;
  insert into sessions (u, exp) values (uu, now() + interval '30 days') returning token into tok;
  perform _log(a, 'Tạo sổ', uu, 'Tạo tài khoản GVCN đầu tiên', null, null);
  return json_build_object('token', tok);
end $$;

create or replace function login(p_u text, p_pin text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare a accounts; st students; f login_fails; tok uuid; uu text := lower(trim(p_u));
begin
  delete from sessions where exp < now();
  delete from hs_sessions where exp < now();
  select * into f from login_fails where u = uu;
  if found and f.n >= 5 and f.last_at > now() - interval '10 minutes' then
    insert into audit (u, action, info) values (uu, 'Đăng nhập bị chặn', 'Sai PIN quá 5 lần');
    return json_build_object('error', 'Nhập sai quá nhiều lần, thử lại sau 10 phút');
  end if;
  select * into a from accounts where u = uu and active;
  if a.u is null then
    -- Học sinh đăng nhập bằng mã học sinh: chỉ được xem điểm của chính mình
    select * into st from students where code = uu and hs_on and not off and pin_hash is not null;
    if st.id is not null and st.pin_hash = crypt(coalesce(p_pin, ''), st.pin_hash) then
      delete from login_fails where u = uu;
      insert into hs_sessions (sid, exp) values (st.id, now() + interval '30 days') returning token into tok;
      insert into audit (u, name, role, action) values (uu, st.name, 'hs', 'Đăng nhập');
      return json_build_object('token', tok);
    end if;
  end if;
  if a.u is null or a.pin_hash <> crypt(coalesce(p_pin, ''), a.pin_hash) then
    insert into login_fails (u, n, last_at) values (uu, 1, now())
      on conflict (u) do update set n = case when login_fails.last_at < now() - interval '10 minutes' then 1 else login_fails.n + 1 end, last_at = now();
    insert into audit (u, name, role, action, info) values (uu, coalesce(a.name, st.name), coalesce(a.role, case when st.id is not null then 'hs' end), 'Đăng nhập sai', case when a.u is null and st.id is null then 'Tên đăng nhập không tồn tại hoặc đã khoá' else 'Sai mã PIN' end);
    return json_build_object('error', 'Sai tên đăng nhập hoặc mã PIN');
  end if;
  delete from login_fails where u = uu;
  -- GVCN giữ đăng nhập 30 ngày, cán bộ lớp theo vai trò (mặc định 7 ngày)
  insert into sessions (u, exp) values (uu, now() + case when a.role = 'gv' then interval '30 days'
    else make_interval(days => greatest(1, least(90, coalesce((_perm(a)->>'phien')::int, 7)))) end) returning token into tok;
  perform _log(a, 'Đăng nhập', null, null, null, null);
  return json_build_object('token', tok);
end $$;

create or replace function logout(tok uuid) returns boolean
language sql security definer set search_path = public as
$$ delete from sessions where token = tok; delete from hs_sessions where token = tok; select true $$;

create or replace function boot(tok uuid) returns json
language plpgsql stable security definer set search_path = public, extensions as $$
declare a accounts; pm jsonb; since date; st students;
begin
  select s.* into st from hs_sessions h join students s on s.id = h.sid
   where h.token = tok and h.exp > now() and s.hs_on and not s.off and s.pin_hash is not null;
  if st.id is not null then
    -- Học sinh: chỉ nhận ghi nhận của chính mình, không có tên người ghi
    return json_build_object(
      'me', json_build_object('u', st.code, 'name', st.name, 'role', 'hs', 'perm', json_build_object('g', '[]'::json, 'xem', 'hs', 'sua', false)),
      'today', _today(), 'first', (select min(d) from entries),
      'cfg', _cfg() - 'roles', 'cats', '[]'::json,
      'students', json_build_array(json_build_object('id', st.id::text, 'name', st.name, 'off', st.off, 'info', st.info - 'gc', 'pv', st.pv)),
      'entries', (select coalesce(json_agg(json_build_object('id', e.id, 'd', e.d, 's', e.s::text, 'c', e.c, 'n', e.n, 'p', e.p, 'note', e.note,
                    't', (extract(epoch from e.t) * 1000)::bigint) order by e.t), '[]'::json) from entries e where e.s = st.id));
  end if;
  a := _auth(tok); pm := _perm(a);
  since := case when a.role = 'gv' then date '1900-01-01'
                when pm->>'xem' = 'hk' then date '1900-01-01'
                when pm->>'xem' = 'thang' then _today() - 70 else _today() - 40 end;
  return json_build_object(
    'me', json_build_object('u', a.u, 'name', a.name, 'role', a.role, 'to', a.to_no, 'perm', pm, 'rten', _cfg()->'roles'->a.role->>'ten'),
    'today', _today(), 'first', (select min(d) from entries),
    'cfg', case when a.role = 'gv' then _cfg() else _cfg() - 'roles' end,
    'cats', _cats(),
    'students', _students(a),
    'entries', (select coalesce(json_agg(_entry_json(e) order by e.t), '[]'::json) from entries e
                 where e.d >= since and (not _byto(a) or e.s in (select id from students where to_no = a.to_no))));
end $$;

create or replace function add_entries(tok uuid, p_d date, p_sids int[], p_cid text, p_note text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare a accounts := _auth(tok); cat cats; maxd int := _rdays(a); res json; names text;
begin
  if a.role <> 'gv' and (p_d > _today() or p_d < _today() - maxd) then
    raise exception 'Cán bộ lớp chỉ ghi được trong % ngày gần đây', maxd;
  end if;
  select * into cat from cats where id = p_cid;
  if not found then raise exception 'Không tìm thấy nội dung trong danh mục'; end if;
  if not _can_group(a, cat.g) then raise exception 'Vai trò của bạn không được ghi mục "%"', cat.g; end if;
  if _byto(a) and a.to_no is null then raise exception 'Tài khoản của bạn chưa được gán tổ, hãy báo GVCN'; end if;
  with ins as (
    insert into entries (d, s, c, n, p, note, by_u, by_name)
    select p_d, st.id, cat.id, cat.n, cat.p, left(coalesce(p_note, ''), 200), a.u, a.name
      from students st
     where st.id = any(p_sids) and not st.off and (not _byto(a) or st.to_no = a.to_no)
    returning *)
  select coalesce(json_agg(_entry_json(ins)), '[]'::json), string_agg((select name from students where id = ins.s), ', ') into res, names from ins;
  if json_array_length(res) = 0 then raise exception 'Chưa chọn học sinh hoặc học sinh không thuộc tổ của bạn'; end if;
  perform _log(a, 'Thêm ghi nhận', to_char(p_d, 'DD/MM/YYYY'), cat.n || ' (' || cat.p || ') · ' || names || case when coalesce(p_note, '') <> '' then ' · ' || p_note else '' end, null, null);
  return res;
end $$;

create or replace function update_entry(tok uuid, p_id uuid, p_cid text, p_note text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare a accounts := _auth(tok); e entries; e2 entries; cat cats;
begin
  select * into e from entries where id = p_id;
  if not found then raise exception 'Ghi nhận không còn nữa'; end if;
  if not _can_modify(a, e) then raise exception 'Bạn không được sửa ghi nhận này'; end if;
  if p_cid is not null and p_cid <> coalesce(e.c, '') then
    select * into cat from cats where id = p_cid;
    if not found then raise exception 'Không tìm thấy nội dung trong danh mục'; end if;
    if not _can_group(a, cat.g) then raise exception 'Vai trò của bạn không được ghi mục "%"', cat.g; end if;
    update entries set c = cat.id, n = cat.n, p = cat.p where id = p_id;
  end if;
  update entries set note = left(coalesce(p_note, note), 200), edited_at = now(), edited_by = a.name where id = p_id returning * into e2;
  perform _log(a, 'Sửa ghi nhận', to_char(e.d, 'DD/MM/YYYY'), (select name from students where id = e.s), _entry_log(e), _entry_log(e2));
  return _entry_json(e2);
end $$;

create or replace function del_entry(tok uuid, p_id uuid) returns boolean
language plpgsql security definer set search_path = public, extensions as $$
declare a accounts := _auth(tok); e entries;
begin
  select * into e from entries where id = p_id;
  if not found then return true; end if;
  if not _can_modify(a, e) then raise exception 'Bạn không được xoá ghi nhận này'; end if;
  delete from entries where id = p_id;
  perform _log(a, 'Xoá ghi nhận', to_char(e.d, 'DD/MM/YYYY'), (select name from students where id = e.s), _entry_log(e), null);
  return true;
end $$;

create or replace function add_students(tok uuid, p_names text[]) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare a accounts := _auth(tok, true); n int;
begin
  insert into students (name)
  select x from (select trim(regexp_replace(unnest(p_names), '^\d+[.)]?\s+', '')) as x) t where x <> '';
  get diagnostics n = row_count;
  perform _log(a, 'Thêm học sinh', n || ' học sinh', left(array_to_string(p_names, ', '), 500), null, null);
  return _students();
end $$;

create or replace function update_student(tok uuid, p_id int, p_name text, p_off boolean, p_to int) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare a accounts := _auth(tok, true); s1 students; s2 students;
begin
  select * into s1 from students where id = p_id;
  if not found then raise exception 'Không tìm thấy học sinh'; end if;
  update students set name = coalesce(nullif(trim(p_name), ''), name), off = coalesce(p_off, off),
         to_no = case when p_to is null then to_no when p_to <= 0 then null else p_to end
   where id = p_id returning * into s2;
  if s1 is distinct from s2 then
    perform _log(a, 'Sửa học sinh', s2.name, null,
      jsonb_build_object('Họ tên', s1.name, 'Nghỉ học', s1.off, 'Tổ', s1.to_no), jsonb_build_object('Họ tên', s2.name, 'Nghỉ học', s2.off, 'Tổ', s2.to_no));
  end if;
  return _students();
end $$;

create or replace function list_accounts(tok uuid) returns json
language plpgsql stable security definer set search_path = public, extensions as $$
begin perform _auth(tok, true); return _accounts(); end $$;

create or replace function save_account(tok uuid, p_u text, p_pin text, p_name text, p_on boolean, p_role text, p_to int) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare me accounts := _auth(tok, true); uu text := lower(trim(p_u)); pin text := nullif(trim(coalesce(p_pin, '')), ''); a1 accounts; a2 accounts;
begin
  if uu !~ '^[a-z0-9._-]{3,30}$' then raise exception 'Tên đăng nhập 3–30 kí tự, chỉ chữ không dấu, số, dấu chấm, gạch'; end if;
  if pin is not null and pin !~ '^[0-9]{4,8}$' then raise exception 'Mã PIN gồm 4–8 chữ số'; end if;
  if uu ~ '^hs[0-9]+$' and not exists (select 1 from accounts where u = uu) then raise exception 'Tên đăng nhập dạng hs + số dành cho học sinh, hãy chọn tên khác'; end if;
  if p_role is not null and p_role not in ('cb','lt','bt','lpht','tt') and not (p_role ~ '^r_[a-z0-9_]{1,30}$' and coalesce(_cfg()->'roles', '{}'::jsonb) ? p_role) then
    raise exception 'Vai trò không hợp lệ'; end if;
  select * into a1 from accounts where u = uu;
  if found then
    if uu = me.u and p_on is false then raise exception 'Không tự khoá tài khoản của mình'; end if;
    update accounts set
      pin_hash = case when pin is null then pin_hash else crypt(pin, gen_salt('bf')) end,
      name = coalesce(nullif(trim(p_name), ''), name),
      active = coalesce(p_on, active),
      role = case when role = 'gv' or p_role is null then role else p_role end,
      to_no = case when p_to is null then to_no when p_to <= 0 then null else p_to end
     where u = uu returning * into a2;
    if pin is not null or p_on is false then delete from sessions where u = uu and token <> tok; end if;
    perform _log(me, 'Sửa tài khoản', uu, case when pin is not null then 'Đổi mã PIN' end,
      jsonb_build_object('Họ tên', a1.name, 'Vai trò', a1.role, 'Tổ', a1.to_no, 'Hoạt động', a1.active),
      jsonb_build_object('Họ tên', a2.name, 'Vai trò', a2.role, 'Tổ', a2.to_no, 'Hoạt động', a2.active));
  else
    if pin is null then raise exception 'Tài khoản mới cần mã PIN'; end if;
    insert into accounts (u, pin_hash, name, role, to_no)
    values (uu, crypt(pin, gen_salt('bf')), coalesce(nullif(trim(p_name), ''), uu), coalesce(p_role, 'cb'), case when p_to > 0 then p_to end)
    returning * into a2;
    perform _log(me, 'Tạo tài khoản', uu, null, null, jsonb_build_object('Họ tên', a2.name, 'Vai trò', a2.role, 'Tổ', a2.to_no));
  end if;
  return _accounts();
end $$;

create or replace function save_settings(tok uuid, p_cfg jsonb, p_cats jsonb) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare a accounts := _auth(tok, true); c1 jsonb := _cfg(); k1 json := _cats();
begin
  if p_cfg is not null then
    if p_cfg ? 'roles' then
      perform 1 from accounts where role ~ '^r_' and not (p_cfg->'roles' ? role);
      if found then
        raise exception 'Không xoá được vai trò "%" vì còn tài khoản đang dùng. Hãy đổi vai trò của các tài khoản đó trước (ở thẻ Tài khoản)',
          (select c1->'roles'->ac.role->>'ten' from accounts ac where ac.role ~ '^r_' and not (p_cfg->'roles' ? ac.role) limit 1);
      end if;
    end if;
    update settings set cfg = cfg || p_cfg where id = 1;
  end if;
  if p_cats is not null then
    if jsonb_typeof(p_cats) <> 'array' or jsonb_array_length(p_cats) = 0 then raise exception 'Danh mục trống'; end if;
    delete from cats where true;  -- Supabase bật safeupdate: DELETE phải có WHERE
    insert into cats (id, g, n, p, ord)
    select left(x->>'id', 40), left(coalesce(nullif(x->>'g', ''), 'Khác'), 80), left(x->>'n', 200), (x->>'p')::numeric, o::int
      from jsonb_array_elements(p_cats) with ordinality as t(x, o)
     where coalesce(x->>'n', '') <> '' and coalesce((x->>'p')::numeric, 0) <> 0;
  end if;
  if c1 is distinct from _cfg() then perform _log(a, 'Sửa cài đặt', 'Thang điểm, quyền', null, c1, _cfg()); end if;
  if k1::jsonb is distinct from _cats()::jsonb then perform _log(a, 'Sửa danh mục', 'Danh mục lỗi và điểm cộng', null, k1::jsonb, _cats()::jsonb); end if;
  return json_build_object('cfg', _cfg(), 'cats', _cats());
end $$;

-- GVCN cấp mã PIN xem điểm cho học sinh. p_ids = null: các em chưa có PIN
create or replace function hs_make_pins(tok uuid, p_ids int[]) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare a accounts := _auth(tok, true); r json;
begin
  update students set code = 'hs' || lpad(id::text, 3, '0') where code is null;
  with pick as (
    select id, (100000 + (('x' || encode(gen_random_bytes(4), 'hex'))::bit(32)::bigint % 900000))::text as pin
      from students where not off and (case when p_ids is null then pin_hash is null else id = any(p_ids) end)),
  upd as (
    update students s set pin_hash = crypt(pick.pin, gen_salt('bf')), hs_on = true from pick where s.id = pick.id
    returning s.id, s.name, s.code, pick.pin)
  select coalesce(json_agg(json_build_object('id', id::text, 'name', name, 'code', code, 'pin', pin) order by id), '[]'::json) into r from upd;
  delete from hs_sessions where sid in (select (x->>'id')::int from json_array_elements(r) x);
  if json_array_length(r) > 0 then
    perform _log(a, 'Cấp PIN học sinh', json_array_length(r) || ' học sinh', (select left(string_agg(x->>'name', ', '), 500) from json_array_elements(r) x), null, null);
  end if;
  return json_build_object('pins', r, 'students', _students());
end $$;

-- Thông tin cơ bản: chỉ giữ các khoá cho phép, mỗi giá trị tối đa 200 kí tự
create or replace function _clean_info(x jsonb) returns jsonb language sql immutable as
$$ select coalesce(jsonb_object_agg(k, left(trim(v), 200)), '{}'::jsonb)
     from jsonb_each_text(coalesce(x, '{}'::jsonb)) as t(k, v)
    where k in ('ns','gt','sdt','ph','sdtph','dc','gc') and trim(coalesce(v, '')) <> '' $$;

create or replace function _info_log(x jsonb) returns jsonb language sql immutable as
$$ select jsonb_build_object('Ngày sinh', x->>'ns', 'Giới tính', x->>'gt', 'SĐT học sinh', x->>'sdt', 'Phụ huynh', x->>'ph',
          'SĐT phụ huynh', x->>'sdtph', 'Địa chỉ', x->>'dc', 'Ghi chú', x->>'gc') $$;

-- GVCN sửa thông tin của một học sinh (thay toàn bộ)
create or replace function save_student_info(tok uuid, p_id int, p_info jsonb) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare a accounts := _auth(tok, true); s1 students; ni jsonb := _clean_info(p_info);
begin
  select * into s1 from students where id = p_id;
  if not found then raise exception 'Không tìm thấy học sinh'; end if;
  if s1.info is distinct from ni then
    update students set info = ni where id = p_id;
    perform _log(a, 'Sửa thông tin học sinh', s1.name, null, _info_log(s1.info), _info_log(ni));
  end if;
  return _students();
end $$;

-- GVCN nhập hàng loạt: p_rows = [{id, info}], ô trống thì giữ thông tin cũ
create or replace function import_student_info(tok uuid, p_rows jsonb) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare a accounts := _auth(tok, true); n int;
begin
  with x as (select (r->>'id')::int id, _clean_info(r->'info') i from jsonb_array_elements(coalesce(p_rows, '[]'::jsonb)) r)
  update students s set info = s.info || x.i from x where s.id = x.id and x.i <> '{}'::jsonb and s.info || x.i is distinct from s.info;
  get diagnostics n = row_count;
  if n > 0 then perform _log(a, 'Sửa thông tin học sinh', n || ' học sinh', 'Nhập hàng loạt từ Excel', null, null); end if;
  return _students();
end $$;

-- Ảnh đại diện: lấy ảnh của những học sinh người gọi được xem
create or replace function get_photos(tok uuid, p_ids int[]) returns json
language plpgsql stable security definer set search_path = public, extensions as $$
declare a accounts; sid int;
begin
  select h.sid into sid from hs_sessions h join students s on s.id = h.sid where h.token = tok and h.exp > now() and s.hs_on and not s.off;
  if sid is null then a := _auth(tok); end if;
  return (select coalesce(json_agg(json_build_object('id', id::text, 'pv', pv, 'photo', photo)), '[]'::json) from students
           where id = any(p_ids) and photo is not null
             and (case when sid is not null then id = sid else (not _byto(a) or to_no = a.to_no) end));
end $$;

-- Đổi ảnh: GVCN đổi cho mọi em; học sinh tự đổi ảnh của chính mình nếu GVCN cho phép (cfg.hsanh, mặc định bật)
create or replace function set_photo(tok uuid, p_id int, p_photo text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare a accounts; sid int; st students; ph text := nullif(p_photo, '');
begin
  select h.sid into sid from hs_sessions h join students s on s.id = h.sid
   where h.token = tok and h.exp > now() and s.hs_on and not s.off and s.pin_hash is not null;
  if sid is null then a := _auth(tok, true);
  else
    if sid <> p_id then raise exception 'Em chỉ đổi được ảnh của mình'; end if;
    if not coalesce((_cfg()->>'hsanh')::boolean, true) then raise exception 'Giáo viên chủ nhiệm đã tắt chức năng học sinh tự đổi ảnh'; end if;
  end if;
  if ph is not null and (ph !~ '^data:image/(webp|jpeg|png);base64,[A-Za-z0-9+/=]+$' or length(ph) > 60000) then
    raise exception 'Ảnh không hợp lệ hoặc quá lớn'; end if;
  update students set photo = ph, pv = pv + 1 where id = p_id returning * into st;
  if not found then raise exception 'Không tìm thấy học sinh'; end if;
  if sid is null then perform _log(a, case when ph is null then 'Xoá ảnh học sinh' else 'Đổi ảnh học sinh' end, st.name, null, null, null);
  else insert into audit (u, name, role, action, target, info) values (st.code, st.name, 'hs', case when ph is null then 'Xoá ảnh học sinh' else 'Đổi ảnh học sinh' end, st.name, 'Học sinh tự đổi'); end if;
  return json_build_object('id', st.id::text, 'pv', st.pv);
end $$;

-- Mọi người (GVCN, cán bộ lớp, học sinh) tự đổi mã PIN của mình: cần đúng PIN cũ
create or replace function change_pin(tok uuid, p_old text, p_new text) returns boolean
language plpgsql security definer set search_path = public, extensions as $$
declare a accounts; st students; np text := trim(coalesce(p_new, ''));
begin
  select s.* into st from hs_sessions h join students s on s.id = h.sid
   where h.token = tok and h.exp > now() and s.hs_on and not s.off and s.pin_hash is not null;
  if st.id is null then a := _auth(tok); end if;
  if np !~ '^[0-9]{4,8}$' then raise exception 'Mã PIN mới gồm 4–8 chữ số'; end if;
  if a.role = 'gv' and np !~ '^[0-9]{6,8}$' then raise exception 'Mã PIN của GVCN gồm 6–8 chữ số'; end if;
  if st.id is not null then
    if st.pin_hash <> crypt(coalesce(p_old, ''), st.pin_hash) then raise exception 'Mã PIN cũ không đúng'; end if;
    update students set pin_hash = crypt(np, gen_salt('bf')) where id = st.id;
    delete from hs_sessions where sid = st.id and token <> tok;
    insert into audit (u, name, role, action, target) values (st.code, st.name, 'hs', 'Tự đổi mã PIN', st.code);
  else
    if a.pin_hash <> crypt(coalesce(p_old, ''), a.pin_hash) then raise exception 'Mã PIN cũ không đúng'; end if;
    update accounts set pin_hash = crypt(np, gen_salt('bf')) where u = a.u;
    delete from sessions where u = a.u and token <> tok;
    perform _log(a, 'Tự đổi mã PIN', a.u, null, null, null);
  end if;
  return true;
end $$;

-- GVCN khoá / mở quyền xem điểm của một học sinh
create or replace function hs_set(tok uuid, p_id int, p_on boolean) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare a accounts := _auth(tok, true); s1 students;
begin
  select * into s1 from students where id = p_id;
  if not found then raise exception 'Không tìm thấy học sinh'; end if;
  update students set hs_on = p_on where id = p_id;
  if not p_on then delete from hs_sessions where sid = p_id; end if;
  if s1.hs_on is distinct from p_on then
    perform _log(a, 'Sửa học sinh', s1.name, case when p_on then 'Mở quyền xem điểm' else 'Khoá quyền xem điểm' end,
      jsonb_build_object('Được xem điểm', s1.hs_on), jsonb_build_object('Được xem điểm', p_on));
  end if;
  return _students();
end $$;

create or replace function list_audit(tok uuid, p_from date, p_to date, p_u text, p_act text) returns json
language plpgsql stable security definer set search_path = public, extensions as $$
begin
  perform _auth(tok, true);
  return (select coalesce(json_agg(json_build_object('id', id, 't', (extract(epoch from t) * 1000)::bigint, 'u', u, 'name', name, 'role', role,
            'action', action, 'target', target, 'info', info, 'before', before, 'after', after) order by t desc), '[]'::json)
    from (select * from audit
           where (p_from is null or (t at time zone 'Asia/Ho_Chi_Minh')::date >= p_from)
             and (p_to is null or (t at time zone 'Asia/Ho_Chi_Minh')::date <= p_to)
             and (coalesce(p_u, '') = '' or u = p_u)
             and (coalesce(p_act, '') = '' or action = p_act)
           order by t desc limit 500) x);
end $$;

-- Xoá lịch sử: chỉ GVCN. p_all = xoá toàn bộ (phải nhập lại mã PIN). Sau khi xoá để lại một dòng ghi lại việc xoá.
create or replace function del_audit(tok uuid, p_ids bigint[], p_all boolean, p_pin text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare a accounts := _auth(tok, true); n int;
begin
  if coalesce(p_all, false) then
    if a.pin_hash <> crypt(coalesce(p_pin, ''), a.pin_hash) then raise exception 'Mã PIN không đúng'; end if;
  elsif coalesce(cardinality(p_ids), 0) = 0 then raise exception 'Chưa chọn dòng nào';
  end if;
  perform set_config('snn.audit_del', 'on', true);
  if coalesce(p_all, false) then delete from audit where true; else delete from audit where id = any(p_ids); end if;
  get diagnostics n = row_count;
  perform set_config('snn.audit_del', 'off', true);
  perform _log(a, 'Xoá lịch sử', null, case when coalesce(p_all, false) then 'Xoá toàn bộ, ' else 'Xoá ' end || n || ' dòng', null, null);
  return json_build_object('n', n);
end $$;

-- Rút ngắn các phiên cán bộ lớp đang có xuống tối đa 7 ngày
update sessions s set exp = least(s.exp, now() + interval '7 days')
 where exists (select 1 from accounts a where a.u = s.u and a.role <> 'gv');

-- Quyền: chỉ các hàm công khai được gọi từ trang web
do $$ declare f record; begin
  for f in select p.oid::regprocedure as sig, p.proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname like '\_%' loop
    execute 'revoke all on function ' || f.sig || ' from public';
    if exists (select 1 from pg_roles where rolname = 'anon') then
      execute 'revoke all on function ' || f.sig || ' from anon, authenticated';
    end if;
  end loop;
  if exists (select 1 from pg_roles where rolname = 'anon') then
    execute 'revoke all on all tables in schema public from anon, authenticated';
    execute 'grant execute on function needs_setup(), init_gvcn(text,text,text), login(text,text), logout(uuid), boot(uuid), add_entries(uuid,date,int[],text,text), update_entry(uuid,uuid,text,text), del_entry(uuid,uuid), add_students(uuid,text[]), update_student(uuid,int,text,boolean,int), list_accounts(uuid), save_account(uuid,text,text,text,boolean,text,int), save_settings(uuid,jsonb,jsonb), list_audit(uuid,date,date,text,text), hs_make_pins(uuid,int[]), hs_set(uuid,int,boolean), save_student_info(uuid,int,jsonb), import_student_info(uuid,jsonb), get_photos(uuid,int[]), set_photo(uuid,int,text), change_pin(uuid,text,text), del_audit(uuid,bigint[],boolean,text) to anon, authenticated';
  end if;
end $$;
