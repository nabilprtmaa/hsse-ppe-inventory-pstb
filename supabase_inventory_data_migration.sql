-- =====================================================================
-- HSSE PPE INVENTORY -- MIGRASI DATA INVENTORY KE SUPABASE
-- =====================================================================
-- Jalankan di: Supabase Dashboard -> SQL Editor -> New query -> Run
-- SETELAH migrasi role/profiles (supabase_role_management_migration.sql)
-- sudah dijalankan, karena RLS di sini bergantung pada tabel
-- public.profiles (kolom "role") yang dibuat di migrasi tersebut.
--
-- AMAN dijalankan pada project existing:
--   - TIDAK membuat project/Supabase baru
--   - TIDAK menyentuh auth.users, profiles, atau data existing lain
--   - TIDAK menghapus/reset apa pun
--   - HANYA membuat tabel baru (CREATE TABLE IF NOT EXISTS) --
--     localStorage aplikasi TIDAK terpengaruh sama sekali oleh script ini
--   - Idempotent: aman dijalankan ulang
--
-- Tabel-tabel ini AWALNYA KOSONG setelah dibuat. Data lama di localStorage
-- baru masuk ke sini setelah Anda menekan tombol "Sinkronkan Sekarang"
-- di halaman User Management > Migrasi Data (admin-only) pada aplikasi.
-- =====================================================================


-- ---------------------------------------------------------------------
-- 0. HELPER: role user saat ini (dipakai semua policy di bawah)
-- ---------------------------------------------------------------------
create or replace function public.user_role()
returns text
language sql
security definer
set search_path = public
stable
as $$
  select role from public.profiles where id = auth.uid();
$$;


-- ---------------------------------------------------------------------
-- 1. MASTER INVENTORY
-- ---------------------------------------------------------------------
create table if not exists public.master (
  id            uuid primary key default gen_random_uuid(),
  kode          text not null unique,
  nama          text,
  kategori      text,
  merk          text,
  ukuran        text,
  satuan        text,
  lokasi        text,
  rak           text,
  supplier      text,
  stok_awal     numeric,
  min           numeric,
  max           numeric,
  kondisi       text,
  status        text,
  tgl_expired   text,
  keterangan    text,
  foto          text,
  created_at    timestamptz,
  created_by    uuid references auth.users(id) on delete set null,
  synced_at     timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- 2. BARANG MASUK
-- ---------------------------------------------------------------------
create table if not exists public.barang_masuk (
  id            uuid primary key default gen_random_uuid(),
  doc           text,
  tanggal       text,
  supplier      text,
  kode          text,
  jumlah        numeric,
  pic           text,
  ket           text,
  foto          text,
  created_at    timestamptz,
  created_by    uuid references auth.users(id) on delete set null,
  synced_at     timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- 3. BARANG KELUAR
-- ---------------------------------------------------------------------
create table if not exists public.barang_keluar (
  id            uuid primary key default gen_random_uuid(),
  doc           text,
  tanggal       text,
  tujuan        text,
  kode          text,
  jumlah        numeric,
  pic           text,
  ket           text,
  foto          text,
  created_at    timestamptz,
  created_by    uuid references auth.users(id) on delete set null,
  synced_at     timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- 4. PEMINJAMAN
-- ---------------------------------------------------------------------
create table if not exists public.peminjaman (
  id            uuid primary key default gen_random_uuid(),
  no            text,
  tanggal       text,
  nama          text,
  dept          text,
  kode          text,
  jumlah        numeric,
  tgl_pinjam    text,
  rencana       text,
  status        text,
  pic           text,
  ket           text,
  foto          text,
  created_at    timestamptz,
  created_by    uuid references auth.users(id) on delete set null,
  synced_at     timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- 5. PENGEMBALIAN
-- ---------------------------------------------------------------------
create table if not exists public.pengembalian (
  id            uuid primary key default gen_random_uuid(),
  no            text,
  no_pinjam     text,
  tanggal       text,
  nama          text,
  dept          text,
  kode          text,
  jumlah        numeric,
  kondisi       text,
  status        text,
  pic           text,
  ket           text,
  foto          text,
  created_at    timestamptz,
  created_by    uuid references auth.users(id) on delete set null,
  synced_at     timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- 6. BARANG RUSAK
-- ---------------------------------------------------------------------
create table if not exists public.barang_rusak (
  id            uuid primary key default gen_random_uuid(),
  no            text,
  tanggal       text,
  kode          text,
  jumlah        numeric,
  penyebab      text,
  tindakan      text,
  status        text,
  foto          text,
  created_at    timestamptz,
  created_by    uuid references auth.users(id) on delete set null,
  synced_at     timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- 7. BARANG HILANG
-- ---------------------------------------------------------------------
create table if not exists public.barang_hilang (
  id            uuid primary key default gen_random_uuid(),
  no            text,
  tanggal       text,
  kode          text,
  jumlah        numeric,
  lokasi        text,
  pic           text,
  status        text,
  ket           text,
  foto          text,
  created_at    timestamptz,
  created_by    uuid references auth.users(id) on delete set null,
  synced_at     timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- 8. EXPIRED LOG
-- ---------------------------------------------------------------------
create table if not exists public.expired_log (
  id            uuid primary key default gen_random_uuid(),
  kode          text,
  tindakan      text,
  tanggal       text,
  pic           text,
  catatan       text,
  created_at    timestamptz,
  created_by    uuid references auth.users(id) on delete set null,
  synced_at     timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- 9. STOCK OPNAME
-- ---------------------------------------------------------------------
create table if not exists public.stock_opname (
  id            uuid primary key default gen_random_uuid(),
  no            text,
  tanggal       text,
  lokasi        text,
  kode          text,
  stok_fisik    numeric,
  pic           text,
  catatan       text,
  foto          text,
  created_at    timestamptz,
  created_by    uuid references auth.users(id) on delete set null,
  synced_at     timestamptz not null default now()
);


-- =====================================================================
-- ROW LEVEL SECURITY
-- Pola untuk semua tabel di atas:
--   - SELECT: semua user yang login boleh baca (aplikasi sudah
--     menerapkan pembatasan tampilan per role di sisi client;
--     Requester juga difilter ke datanya sendiri di sisi client).
--   - INSERT/UPDATE/DELETE: hanya role yang sesuai dengan hak akses
--     modul tsb pada spesifikasi role Anda sebelumnya.
-- CATATAN: SELECT longgar ini konsisten dengan desain saat ini (semua
-- modul memang perlu bisa "dibaca" untuk perhitungan stok gabungan di
-- Dashboard). Jika ke depan perlu SELECT lebih ketat per role, ini
-- bisa diperketat terpisah -- di luar scope migrasi kali ini.
-- =====================================================================

-- master, barang_masuk, barang_keluar, barang_rusak, barang_hilang,
-- expired_log, stock_opname: tulis hanya administrator & hsse_officer
do $$
declare
  t text;
begin
  foreach t in array array['master','barang_masuk','barang_keluar','barang_rusak','barang_hilang','expired_log','stock_opname']
  loop
    execute format('alter table public.%I enable row level security', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
    execute format('drop policy if exists "%1$s_select_all" on public.%1$s', t);
    execute format('create policy "%1$s_select_all" on public.%1$s for select using (true)', t);
    execute format('drop policy if exists "%1$s_write_officer" on public.%1$s', t);
    execute format(
      'create policy "%1$s_write_officer" on public.%1$s for all
       using (public.user_role() in (''administrator'',''hsse_officer''))
       with check (public.user_role() in (''administrator'',''hsse_officer''))', t);
  end loop;
end $$;

-- peminjaman, pengembalian: tulis oleh administrator, hsse_officer, DAN requester
do $$
declare
  t text;
begin
  foreach t in array array['peminjaman','pengembalian']
  loop
    execute format('alter table public.%I enable row level security', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
    execute format('drop policy if exists "%1$s_select_all" on public.%1$s', t);
    execute format('create policy "%1$s_select_all" on public.%1$s for select using (true)', t);
    execute format('drop policy if exists "%1$s_write_officer" on public.%1$s', t);
    execute format(
      'create policy "%1$s_write_officer" on public.%1$s for all
       using (public.user_role() in (''administrator'',''hsse_officer'',''requester''))
       with check (public.user_role() in (''administrator'',''hsse_officer'',''requester''))', t);
  end loop;
end $$;


-- =====================================================================
-- CATATAN PENTING
-- =====================================================================
-- 1. Tabel-tabel di atas KOSONG sampai Anda menjalankan sinkronisasi
--    dari aplikasi (tombol "Sinkronkan Sekarang" di User Management).
-- 2. localStorage browser TIDAK dihapus oleh migrasi ini maupun oleh
--    proses sinkronisasi -- tetap menjadi cadangan aktif.
-- 3. Aplikasi masih membaca dari localStorage seperti biasa sampai
--    Anda secara sadar mengaktifkan "sumber data Supabase" (langkah
--    terpisah, belum dilakukan otomatis).
-- 4. Kolom "created_by" (uuid -> auth.users.id, ON DELETE SET NULL):
--    ditambahkan untuk kebutuhan audit/relasi user di masa depan.
--    TIDAK punya default value secara sengaja -- kode sinkronisasi
--    (syncPushAll di aplikasi) belum mengisi kolom ini, jadi akan
--    tetap NULL untuk seluruh data hasil migrasi awal. Ini disengaja:
--    data lama di localStorage tidak pernah mencatat siapa user
--    Supabase yang membuatnya (form hanya menyimpan nama sebagai
--    teks bebas), jadi mengisi otomatis dengan auth.uid() saat
--    sinkronisasi akan SALAH atribusi (semua tercatat sebagai admin
--    yang menjalankan sinkronisasi). Pengisian created_by yang benar
--    untuk data BARU baru bisa dilakukan setelah HTML/JS diperbarui
--    (di luar scope revisi SQL ini sesuai permintaan Anda).
-- 5. Tidak ada foreign key formal dari kolom "kode" ke public.master(kode)
--    (atau "no_pinjam" ke public.peminjaman(no)) -- ini SENGAJA, karena
--    aplikasi existing sudah menoleransi kode yang tidak lagi ada di
--    Master (lihat deleteMaster(): menghapus item Master TIDAK ikut
--    menghapus transaksi terkait). Menambahkan FK ketat berisiko
--    membuat sinkronisasi GAGAL jika ada data lama yang kode-nya sudah
--    tidak match persis dengan Master saat ini. Lihat bagian "risiko"
--    di ringkasan review untuk detail trade-off ini.
