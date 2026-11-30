import { createHash, randomUUID } from 'node:crypto';
import { z } from 'zod';

const id = z.string().regex(/^[a-zA-Z0-9-]{1,80}$/);
const text = (min, max) => z.string().trim().min(min).max(max);
const timestamp = z.iso.datetime({ offset: true });
const money = z.number().int().min(0).max(10000000);

export const deliverySelectionSchema = z.object({
  areaId: id,
  slotId: id,
  verificationId: id,
  expiresAt: timestamp,
}).strict();

const addressSchema = z.object({
  id,
  label: text(10, 300),
  aliases: z.array(text(10, 300)).max(20).default([]),
  active: z.boolean(),
}).strict();

const slotSchema = z.object({
  id,
  startsAt: timestamp,
  endsAt: timestamp,
  cutoffAt: timestamp,
  capacity: z.number().int().min(0).max(10000),
  surcharge: money.default(0),
  active: z.boolean(),
}).strict()
  .refine(s => Date.parse(s.cutoffAt) <= Date.parse(s.startsAt) && Date.parse(s.endsAt) > Date.parse(s.startsAt), 'Thời gian khung giao không hợp lệ.');

const areaSchema = z.object({
  id,
  name: text(1, 100),
  active: z.boolean(),
  fee: money,
  freeAbove: money.nullable().default(null),
  addresses: z.array(addressSchema).max(1000),
  slots: z.array(slotSchema).max(1000),
}).strict();

export const deliverySettingsSchema = z.object({
  enabled: z.boolean(),
  areas: z.array(areaSchema).max(100),
}).strict().superRefine((value, ctx) => {
  const unique = (values, path) => {
    if (new Set(values).size !== values.length) ctx.addIssue({ code: 'custom', path, message: 'Mã không được trùng.' });
  };
  unique(value.areas.map(a => a.id), ['areas']);
  for (const [i, a] of value.areas.entries()) {
    unique(a.addresses.map(x => x.id), ['areas', i, 'addresses']);
    unique(a.slots.map(x => x.id), ['areas', i, 'slots']);
  }
  if (value.enabled && !value.areas.some(a => a.active && a.addresses.some(v => v.active) && a.slots.some(s => s.active && s.capacity > 0))) {
    ctx.addIssue({ code: 'custom', path: ['enabled'], message: 'Cần ít nhất một vùng, địa chỉ và khung giờ đang phục vụ.' });
  }
});

export const normalizeAddress = value => value.normalize('NFC').trim().replace(/\s+/gu, ' ').toLocaleLowerCase('vi-VN');
const hash = value => createHash('sha256').update(value).digest('hex');
const fail = (code, message, status = 409, extra = {}) => { throw Object.assign(new Error(message), { code, status, ...extra }); };
const vnDayFmt = new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Ho_Chi_Minh', year: 'numeric', month: '2-digit', day: '2-digit' });
const dateInVN = value => vnDayFmt.format(new Date(value));

/** Async dual-dialect (SQLite + PostgreSQL) Delivery v1 engine. */
export function createDelivery(db, { enabled = false, now = Date.now, freeShipping = () => false } = {}) {
  const readSettings = async (conn = db, lock = false) => {
    const suffix = lock && conn.dialect === 'postgres' ? ' FOR UPDATE' : '';
    const row = await conn.get(`SELECT revision, data FROM delivery_settings WHERE id = 1${suffix}`);
    if (!row) return { revision: 'init', settings: { enabled: false, areas: [] }, available: enabled };
    return { revision: row.revision, settings: JSON.parse(row.data), available: enabled };
  };

  const isActive = async (conn = db) => enabled && (await readSettings(conn)).settings.enabled;

  const requireActive = async (conn = db) => {
    const config = await readSettings(conn);
    if (!enabled || !config.settings.enabled) fail('DELIVERY_UNAVAILABLE', 'Dịch vụ giao theo khung giờ chưa được mở.');
    return config;
  };

  const areaFrom = (config, areaId) => {
    const a = config.settings.areas.find(x => x.id === areaId && x.active);
    if (!a) fail('AREA_UNAVAILABLE', 'Khu vực không còn được phục vụ.');
    return a;
  };

  const reservedCount = async (conn, areaId, slotId) => {
    const r = await conn.get('SELECT COUNT(*) AS total FROM delivery_reservations WHERE area_id = ? AND slot_id = ? AND released = 0', areaId, slotId);
    return Number(r?.total || 0);
  };

  const cleanup = async (conn = db) => {
    const ts = now();
    await conn.run('DELETE FROM delivery_verifications WHERE expires_at <= ?', ts);
    await conn.run('DELETE FROM delivery_quotes WHERE expires_at <= ?', ts);
  };

  async function saveSettings(value, actor, audit) {
    const { expectedRevision, settings: input } = z.object({ expectedRevision: text(1, 100), settings: deliverySettingsSchema }).strict().parse(value);
    return db.transaction(async (tx) => {
      const previous = await readSettings(tx, true);
      if (previous.revision !== expectedRevision) fail('DELIVERY_SETTINGS_CHANGED', 'Cấu hình vừa được người khác cập nhật. Tải lại trước khi lưu.');
      for (const a of input.areas) {
        for (const s of a.slots) {
          const prevSlot = previous.settings.areas.find(x => x.id === a.id)?.slots.find(x => x.id === s.id);
          const countRow = await tx.get('SELECT COUNT(*) AS total FROM delivery_reservations WHERE area_id = ? AND slot_id = ? AND released = 0', a.id, s.id);
          const taken = Number(countRow?.total || 0);
          if (taken > 0) {
            if (!prevSlot || prevSlot.startsAt !== s.startsAt || prevSlot.endsAt !== s.endsAt || prevSlot.cutoffAt !== s.cutoffAt || s.capacity < taken) {
              fail('SLOT_ALREADY_BOOKED', 'Không thể đổi thời gian hoặc giảm sức chứa dưới số đơn đã giữ chỗ cho khung giao này.');
            }
          }
        }
      }
      for (const prevArea of previous.settings.areas) {
        for (const prevSlot of prevArea.slots) {
          const stillExists = input.areas.some(a => a.id === prevArea.id && a.slots.some(s => s.id === prevSlot.id));
          if (!stillExists) {
            const taken = await reservedCount(tx, prevArea.id, prevSlot.id);
            if (taken > 0) fail('SLOT_ALREADY_BOOKED', 'Không thể xóa khung giờ đã có đơn giữ chỗ.');
          }
        }
      }
      const revision = randomUUID();
      await tx.run('UPDATE delivery_settings SET revision = ?, data = ? WHERE id = 1', revision, JSON.stringify(input));
      // Never log verified addresses or phone numbers in policy audit entries.
      await audit(actor, 'delivery.settings', 'delivery_settings', { enabled: input.enabled, areaCount: input.areas.length, revision }, tx);
      return { revision, settings: input, available: enabled };
    });
  }

  async function verify(value, sessionHash) {
    const body = z.object({ areaId: id, address: text(10, 300), candidateId: id.optional() }).strict().parse(value);
    const config = await requireActive();
    const a = areaFrom(config, body.areaId);
    const matches = a.addresses.filter(x => x.active && [x.label, ...x.aliases].some(label => normalizeAddress(label) === normalizeAddress(body.address)));
    if (!matches.length) return { status: 'unsupported', message: 'Địa chỉ chưa có trong danh sách được cửa hàng xác nhận. Vui lòng kiểm tra lại hoặc liên hệ cửa hàng.' };
    if (!body.candidateId && matches.length > 1) return { status: 'ambiguous', candidates: matches.map(x => ({ id: x.id, label: x.label })) };
    const address = body.candidateId ? matches.find(x => x.id === body.candidateId) : matches[0];
    if (!address) fail('ADDRESS_AMBIGUOUS', 'Địa chỉ đã chọn không khớp yêu cầu kiểm tra.', 400);
    await cleanup();
    const verificationId = randomUUID();
    const expires = now() + 15 * 60000;
    await db.run(
      'INSERT INTO delivery_verifications (id, session_hash, area_id, address_id, input_hash, address, expires_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
      verificationId, sessionHash, a.id, address.id, hash(normalizeAddress(body.address)), address.label, expires,
    );
    await db.run(
      'DELETE FROM delivery_verifications WHERE session_hash = ? AND id NOT IN (SELECT id FROM delivery_verifications WHERE session_hash = ? ORDER BY expires_at DESC LIMIT 100)',
      sessionHash, sessionHash,
    );
    return { status: 'verified', verificationId, areaId: a.id, address: address.label, expiresAt: new Date(expires).toISOString() };
  }

  async function slots(query) {
    const { areaId, date } = z.object({ areaId: id, date: z.iso.date() }).strict().parse(query);
    const config = await requireActive();
    const a = areaFrom(config, areaId);
    await cleanup();
    if (date < dateInVN(now()) || date > dateInVN(now() + 90 * 86400000)) {
      fail('SLOT_DATE_INVALID', 'Chọn ngày từ hôm nay đến tối đa 90 ngày tới.', 400);
    }
    const daySlots = a.slots.filter(s => dateInVN(s.startsAt) === date);
    const out = [];
    for (const s of daySlots) {
      const taken = await reservedCount(db, a.id, s.id);
      out.push({
        id: s.id,
        startsAt: s.startsAt,
        endsAt: s.endsAt,
        cutoffAt: s.cutoffAt,
        available: s.active && Date.parse(s.cutoffAt) > now() && Date.parse(s.startsAt) > now() && taken < s.capacity,
      });
    }
    return { revision: config.revision, slots: out };
  }

  async function context(conn, selection, sessionHash, address) {
    const config = await requireActive(conn);
    const a = areaFrom(config, selection.areaId);
    const verification = await conn.get('SELECT * FROM delivery_verifications WHERE id = ? AND session_hash = ?', selection.verificationId, sessionHash);
    if (!verification || Number(verification.expires_at) <= now()) {
      fail('ADDRESS_VERIFICATION_EXPIRED', 'Xác minh địa chỉ đã hết hạn. Vui lòng kiểm tra lại.');
    }
    const entry = a.addresses.find(x => x.id === verification.address_id && x.active && x.label === verification.address && [x.label, ...x.aliases].some(v => hash(normalizeAddress(v)) === verification.input_hash));
    if (verification.area_id !== a.id || !entry) fail('ADDRESS_UNSUPPORTED', 'Địa chỉ không còn được phục vụ trong khu vực này.');
    if (address !== undefined && hash(normalizeAddress(address)) !== verification.input_hash) fail('ADDRESS_CHANGED', 'Địa chỉ đã thay đổi sau khi xác minh. Vui lòng kiểm tra lại.');
    if (conn.dialect === 'postgres') await conn.get('SELECT revision FROM delivery_settings WHERE id = 1 FOR UPDATE');
    const slot = a.slots.find(s => s.id === selection.slotId && s.active);
    const taken = slot ? await reservedCount(conn, a.id, slot.id) : 0;
    if (!slot || slot.capacity <= taken) fail('SLOT_UNAVAILABLE', 'Khung giờ đã hết chỗ hoặc không còn được phục vụ.');
    if (dateInVN(slot.startsAt) > dateInVN(now() + 90 * 86400000)) fail('SLOT_DATE_INVALID', 'Chỉ nhận đơn tối đa 90 ngày tới.', 400);
    if (Date.parse(slot.cutoffAt) <= now() || Date.parse(slot.startsAt) <= now()) fail('SLOT_CUTOFF', 'Khung giờ đã qua thời hạn nhận đơn.');
    return { config, area: a, slot, verification };
  }

  async function makeQuote(conn, base, selection, sessionHash, address) {
    const ctx = await context(conn, selection, sessionHash, address);
    const { config, area: a, slot, verification } = ctx;
    const isFree = await freeShipping(conn, base.coupon);
    const shipping = isFree ? 0 : (a.freeAbove !== null && base.subtotal >= a.freeAbove ? 0 : a.fee) + slot.surcharge;
    const delivery = { areaId: a.id, slotId: slot.id, verificationId: verification.id, expiresAt: new Date(Number(verification.expires_at)).toISOString() };
    const result = { ...base, shipping, total: Math.max(0, base.subtotal - base.discount - (base.pointsDiscount || 0) + shipping), delivery };
    delete result.fingerprint;
    const snapshot = { ...delivery, areaName: a.name, address: verification.address, startsAt: slot.startsAt, endsAt: slot.endsAt, cutoffAt: slot.cutoffAt, settingsRevision: config.revision, verificationMethod: 'store-address-list' };
    const fingerprint = hash(JSON.stringify({ result, snapshot, inputHash: verification.input_hash }));
    const expiresAt = new Date(Math.min(now() + 5 * 60000, Number(verification.expires_at), Date.parse(slot.cutoffAt))).toISOString();
    return { quote: { ...result, fingerprint, expiresAt }, snapshot };
  }

  async function issueQuote(base, selection, sessionHash) {
    const result = await makeQuote(db, base, selection, sessionHash);
    await cleanup(db);
    await db.run(
      'INSERT INTO delivery_quotes (session_hash, fingerprint, expires_at) VALUES (?, ?, ?) ON CONFLICT(session_hash, fingerprint) DO UPDATE SET expires_at = excluded.expires_at',
      sessionHash, result.quote.fingerprint, Date.parse(result.quote.expiresAt),
    );
    await db.run(
      'DELETE FROM delivery_quotes WHERE session_hash = ? AND fingerprint NOT IN (SELECT fingerprint FROM delivery_quotes WHERE session_hash = ? ORDER BY expires_at DESC LIMIT 100)',
      sessionHash, sessionHash,
    );
    return result.quote;
  }

  async function prepareOrder(tx, base, body, sessionHash) {
    if (!body.delivery) fail('DELIVERY_REQUIRED', 'Vui lòng xác minh địa chỉ và chọn khung giờ giao hàng.', 400);
    const result = await makeQuote(tx, base, body.delivery, sessionHash, body.customer.address);
    const issued = await tx.get('SELECT expires_at FROM delivery_quotes WHERE session_hash = ? AND fingerprint = ?', sessionHash, body.expectedFingerprint || '');
    if (!issued || Number(issued.expires_at) <= now() || body.expectedFingerprint !== result.quote.fingerprint) {
      fail('QUOTE_CHANGED', 'Báo giá đã thay đổi hoặc hết hạn. Vui lòng kiểm tra và xác nhận lại.', 409, { latestQuote: result.quote });
    }
    return { totals: result.quote, snapshot: result.snapshot };
  }

  return {
    isActive,
    settings: () => readSettings(db),
    saveSettings,
    verify,
    slots,
    issueQuote,
    prepareOrder,
    areas: async () => {
      const config = await requireActive();
      await cleanup();
      return { revision: config.revision, areas: config.settings.areas.map(({ id: aid, name, active }) => ({ id: aid, name, active })) };
    },
    reserve: (tx, order) => tx.run(
      'INSERT INTO delivery_reservations (order_id, area_id, slot_id) VALUES (?, ?, ?)',
      order.id, order.delivery.areaId, order.delivery.slotId,
    ),
    release: (tx, orderId) => tx.run(
      'UPDATE delivery_reservations SET released = 1 WHERE order_id = ? AND released = 0',
      orderId,
    ),
  };
}
