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

alter table accounts enable row level security;
alter table sessions enable row level security;
alter table login_fails enable row level security;
alter table students enable row level security;
alter table cats enable row level security;
alter table settings enable row level security;
alter table entries enable row level security;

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

create or replace function _students() returns json language sql stable security definer set search_path = public as
$$ select coalesce(json_agg(json_build_object('id', id::text, 'name', name, 'off', off) order by id), '[]'::json) from students $$;

create or replace function _accounts() returns json language sql stable security definer set search_path = public as
$$ select coalesce(json_agg(json_build_object('u', u, 'name', name, 'role', role, 'on', active) order by role desc, created_at), '[]'::json) from accounts $$;

create or replace function _entry_json(e entries) returns json language sql immutable as
$$ select json_build_object('id', e.id, 'd', e.d, 's', e.s::text, 'c', e.c, 'n', e.n, 'p', e.p, 'note', e.note, 'by', coalesce(e.by_name, ''), 'byu', coalesce(e.by_u, ''), 't', (extract(epoch from e.t) * 1000)::bigint) $$;

-- ---------------------------------------------------------------------
-- Hàm trang web gọi
-- ---------------------------------------------------------------------
create or replace function needs_setup() returns boolean
language sql stable security definer set search_path = public as
$$ select not exists (select 1 from accounts) $$;

create or replace function init_gvcn(p_u text, p_pin text, p_name text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare tok uuid; uu text := lower(trim(p_u));
begin
  lock table accounts in exclusive mode;
  if exists (select 1 from accounts) then raise exception 'Sổ đã có tài khoản GVCN'; end if;
  if uu !~ '^[a-z0-9._-]{3,30}$' then raise exception 'Tên đăng nhập 3–30 kí tự, chỉ chữ không dấu, số, dấu chấm, gạch'; end if;
  if p_pin !~ '^[0-9]{6,8}$' then raise exception 'Mã PIN của GVCN gồm 6–8 chữ số'; end if;
  insert into accounts (u, pin_hash, name, role) values (uu, crypt(p_pin, gen_salt('bf')), coalesce(nullif(trim(p_name), ''), 'Giáo viên chủ nhiệm'), 'gv');
  insert into sessions (u, exp) values (uu, now() + interval '30 days') returning token into tok;
  return json_build_object('token', tok);
end $$;

create or replace function login(p_u text, p_pin text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare a accounts; f login_fails; tok uuid; uu text := lower(trim(p_u));
begin
  delete from sessions where exp < now();
  select * into f from login_fails where u = uu;
  if found and f.n >= 5 and f.last_at > now() - interval '10 minutes' then
    return json_build_object('error', 'Nhập sai quá nhiều lần, thử lại sau 10 phút');
  end if;
  select * into a from accounts where u = uu and active;
  if not found or a.pin_hash <> crypt(coalesce(p_pin, ''), a.pin_hash) then
    insert into login_fails (u, n, last_at) values (uu, 1, now())
      on conflict (u) do update set n = case when login_fails.last_at < now() - interval '10 minutes' then 1 else login_fails.n + 1 end, last_at = now();
    return json_build_object('error', 'Sai tên đăng nhập hoặc mã PIN');
  end if;
  delete from login_fails where u = uu;
  insert into sessions (u, exp) values (uu, now() + interval '30 days') returning token into tok;
  return json_build_object('token', tok);
end $$;

create or replace function logout(tok uuid) returns boolean
language sql security definer set search_path = public as
$$ delete from sessions where token = tok; select true $$;

create or replace function boot(tok uuid) returns json
language plpgsql stable security definer set search_path = public, extensions as $$
declare a accounts := _auth(tok); cfg jsonb; since date;
begin
  select s.cfg into cfg from settings s where id = 1;
  since := case when a.role = 'gv' then date '1900-01-01'
                when cfg->>'cbxem' = 'thang' then _today() - 70 else _today() - 40 end;
  return json_build_object(
    'me', json_build_object('u', a.u, 'name', a.name, 'role', a.role),
    'today', _today(),
    'cfg', cfg,
    'cats', (select coalesce(json_agg(json_build_object('id', id, 'g', g, 'n', n, 'p', p) order by ord, id), '[]'::json) from cats),
    'students', _students(),
    'entries', (select coalesce(json_agg(_entry_json(e) order by e.t), '[]'::json) from entries e where e.d >= since));
end $$;

create or replace function add_entries(tok uuid, p_d date, p_sids int[], p_cid text, p_note text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare a accounts := _auth(tok); cat cats; maxd int; res json;
begin
  select coalesce((cfg->>'days')::int, 7) into maxd from settings where id = 1;
  if a.role <> 'gv' and (p_d > _today() or p_d < _today() - maxd) then
    raise exception 'Cán bộ lớp chỉ ghi được trong % ngày gần đây', maxd;
  end if;
  select * into cat from cats where id = p_cid;
  if not found then raise exception 'Không tìm thấy nội dung trong danh mục'; end if;
  with ins as (
    insert into entries (d, s, c, n, p, note, by_u, by_name)
    select p_d, st.id, cat.id, cat.n, cat.p, left(coalesce(p_note, ''), 200), a.u, a.name
      from students st where st.id = any(p_sids) and not st.off
    returning *)
  select coalesce(json_agg(_entry_json(ins)), '[]'::json) into res from ins;
  if json_array_length(res) = 0 then raise exception 'Chưa chọn học sinh'; end if;
  return res;
end $$;

create or replace function del_entry(tok uuid, p_id uuid) returns boolean
language plpgsql security definer set search_path = public, extensions as $$
declare a accounts := _auth(tok); e entries;
begin
  select * into e from entries where id = p_id;
  if not found then return true; end if;
  if a.role <> 'gv' and (e.by_u is distinct from a.u or (e.t at time zone 'Asia/Ho_Chi_Minh')::date <> _today()) then
    raise exception 'Cán bộ lớp chỉ xoá được ghi nhận của mình trong ngày';
  end if;
  delete from entries where id = p_id;
  return true;
end $$;

create or replace function add_students(tok uuid, p_names text[]) returns json
language plpgsql security definer set search_path = public, extensions as $$
begin
  perform _auth(tok, true);
  insert into students (name)
  select x from (select trim(regexp_replace(unnest(p_names), '^\d+[.)]?\s+', '')) as x) t where x <> '';
  return _students();
end $$;

create or replace function update_student(tok uuid, p_id int, p_name text, p_off boolean) returns json
language plpgsql security definer set search_path = public, extensions as $$
begin
  perform _auth(tok, true);
  update students set name = coalesce(nullif(trim(p_name), ''), name), off = coalesce(p_off, off) where id = p_id;
  return _students();
end $$;

create or replace function list_accounts(tok uuid) returns json
language plpgsql stable security definer set search_path = public, extensions as $$
begin perform _auth(tok, true); return _accounts(); end $$;

create or replace function save_account(tok uuid, p_u text, p_pin text, p_name text, p_on boolean) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare me accounts := _auth(tok, true); uu text := lower(trim(p_u)); pin text := nullif(trim(coalesce(p_pin, '')), '');
begin
  if uu !~ '^[a-z0-9._-]{3,30}$' then raise exception 'Tên đăng nhập 3–30 kí tự, chỉ chữ không dấu, số, dấu chấm, gạch'; end if;
  if pin is not null and pin !~ '^[0-9]{4,8}$' then raise exception 'Mã PIN gồm 4–8 chữ số'; end if;
  if exists (select 1 from accounts where u = uu) then
    if uu = me.u and p_on is false then raise exception 'Không tự khoá tài khoản của mình'; end if;
    update accounts set
      pin_hash = case when pin is null then pin_hash else crypt(pin, gen_salt('bf')) end,
      name = coalesce(nullif(trim(p_name), ''), name),
      active = coalesce(p_on, active)
     where u = uu;
    if pin is not null or p_on is false then delete from sessions where u = uu and token <> tok; end if;
  else
    if pin is null then raise exception 'Tài khoản mới cần mã PIN'; end if;
    insert into accounts (u, pin_hash, name, role) values (uu, crypt(pin, gen_salt('bf')), coalesce(nullif(trim(p_name), ''), uu), 'cb');
  end if;
  return _accounts();
end $$;

create or replace function save_settings(tok uuid, p_cfg jsonb, p_cats jsonb) returns json
language plpgsql security definer set search_path = public, extensions as $$
begin
  perform _auth(tok, true);
  if p_cfg is not null then
    update settings set cfg = cfg || (p_cfg - 'unused') where id = 1;
  end if;
  if p_cats is not null then
    if jsonb_typeof(p_cats) <> 'array' or jsonb_array_length(p_cats) = 0 then raise exception 'Danh mục trống'; end if;
    delete from cats;
    insert into cats (id, g, n, p, ord)
    select left(x->>'id', 40), left(coalesce(nullif(x->>'g', ''), 'Khác'), 80), left(x->>'n', 200), (x->>'p')::numeric, o::int
      from jsonb_array_elements(p_cats) with ordinality as t(x, o)
     where coalesce(x->>'n', '') <> '' and coalesce((x->>'p')::numeric, 0) <> 0;
  end if;
  return json_build_object('cfg', (select cfg from settings where id = 1),
    'cats', (select coalesce(json_agg(json_build_object('id', id, 'g', g, 'n', n, 'p', p) order by ord, id), '[]'::json) from cats));
end $$;

-- Quyền: chỉ các hàm công khai được gọi từ trang web
revoke all on function _auth(uuid, boolean), _students(), _accounts(), _entry_json(entries), _today() from public;
do $$ begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    execute 'revoke all on all tables in schema public from anon, authenticated';
    execute 'revoke all on function _auth(uuid, boolean), _students(), _accounts(), _entry_json(entries), _today() from anon, authenticated';
    execute 'grant execute on function needs_setup(), init_gvcn(text,text,text), login(text,text), logout(uuid), boot(uuid), add_entries(uuid,date,int[],text,text), del_entry(uuid,uuid), add_students(uuid,text[]), update_student(uuid,int,text,boolean), list_accounts(uuid), save_account(uuid,text,text,text,boolean), save_settings(uuid,jsonb,jsonb) to anon, authenticated';
  end if;
end $$;
