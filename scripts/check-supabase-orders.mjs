import { Client } from 'pg';
import { pathToFileURL } from 'node:url';

class CheckError extends Error {}

export async function checkSupabaseOrders(env, orderId, makeClient = config => new Client(config)) {
  const connection = env.SUPABASE_DB_URL || env.POSTGRES_URL || env.DATABASE_URL;
  if (!connection) throw new CheckError('Chưa cấu hình SUPABASE_DB_URL cho backend.');
  let url;
  try { url = new URL(connection); } catch { throw new CheckError('Chuỗi kết nối PostgreSQL không hợp lệ.'); }
  if (!['postgres:', 'postgresql:'].includes(url.protocol) || !url.hostname || !url.username)
    throw new CheckError('Cần chuỗi kết nối PostgreSQL trong mục Connect của dự án Supabase.');
  const schema = env.SUPABASE_DB_SCHEMA || 'public';
  if (!/^[a-z_][a-z0-9_]{0,62}$/.test(schema)) throw new CheckError('Tên schema PostgreSQL không hợp lệ.');
  if (orderId !== undefined && !/^VN-[A-Z0-9]{8}$/.test(orderId)) throw new CheckError('Mã đơn thử cần có dạng VN-1234ABCD.');

  // Construct explicit fields so URI parameters cannot override certificate verification.
  const client = makeClient({
    host: url.hostname, port: Number(url.port || 5432), user: decodeURIComponent(url.username),
    password: decodeURIComponent(url.password), database: decodeURIComponent(url.pathname.slice(1) || 'postgres'),
    ssl: { rejectUnauthorized: true }, connectionTimeoutMillis: 8000, query_timeout: 10000,
    application_name: 'konni-order-check',
  });
  try {
    await client.connect();
    await client.query('BEGIN READ ONLY');
    await client.query("SET LOCAL statement_timeout = '5s'");
    const table = '"' + schema + '"."orders"';
    await client.query('SELECT id FROM ' + table + ' LIMIT 0');
    if (orderId !== undefined) {
      const {rowCount} = await client.query('SELECT 1 FROM ' + table + ' WHERE id::text = $1 LIMIT 2', [orderId]);
      if (!rowCount) throw new CheckError('Đã đọc được bảng orders. Chưa tìm thấy mã đơn trong phạm vi quyền hiện tại.');
      if (rowCount !== 1) throw new CheckError('Mã đơn xuất hiện nhiều hơn một lần.');
    }
    await client.query('ROLLBACK');
    return orderId ? 'Đã tìm thấy đúng một bản ghi cho mã đơn kiểm tra.' : 'Kết nối PostgreSQL thành công, đọc được cột orders.id.';
  } finally { await client.end(); }
}

export function safeMessage(error) {
  if (error instanceof CheckError) return error.message;
  const reasons = {
    '28P01':'Kiểm tra tài khoản và mật khẩu database.',
    '42501':'Tài khoản thiếu quyền đọc bảng hoặc schema.',
    '42P01':'Chưa tìm thấy bảng orders trong schema đã chọn.',
    '42703':'Bảng orders thiếu cột id.',
    ENOTFOUND:'Kiểm tra hostname và khả năng phân giải DNS.',
    ENETUNREACH:'Kiểm tra kết nối mạng hoặc dùng địa chỉ Session pooler.',
    SELF_SIGNED_CERT_IN_CHAIN:'Cấu hình CA của dự án qua NODE_EXTRA_CA_CERTS.',
    UNABLE_TO_VERIFY_LEAF_SIGNATURE:'Cấu hình CA của dự án qua NODE_EXTRA_CA_CERTS.',
  };
  return reasons[error?.code] || 'Chưa kiểm tra được PostgreSQL. Kiểm tra cấu hình, mạng và chứng chỉ TLS.';
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  try {
    if (process.argv.length > 3) throw new CheckError('Lệnh chỉ nhận một mã đơn tùy chọn.');
    console.log(await checkSupabaseOrders(process.env, process.argv[2]));
  } catch (error) { console.error(safeMessage(error)); process.exitCode = 1; }
}
