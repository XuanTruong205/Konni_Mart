import {addressMatchesZone} from './zone-validation.mjs';
import { DomainError } from './stock-ledger.mjs';

const vnZone = 'Asia/Ho_Chi_Minh';
const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function scheduledDeliveryEnabled() {
  return process.env.KONNI_SCHEDULED_DELIVERY === '1';
}

function normalizeAddress(value) {
  return String(value ?? '').toLowerCase().normalize('NFD')
    .replace(/\p{M}/gu, '').replace(/đ/g, 'd').replace(/[^a-z0-9]+/g, ' ').trim();
}

function containsAddressPart(address, part) {
  const key = normalizeAddress(part);
  return key !== '' && (' ' + address + ' ').includes(' ' + key + ' ');
}

function serviceDate(offset) {
  return new Date(Date.now() + offset * 86400000).toLocaleDateString('en-CA', { timeZone: vnZone });
}

function validateDate(date) {
  if (![0, 1, 2].some((offset) => date === serviceDate(offset))) {
    throw new DomainError('INVALID_DELIVERY_DATE', 'Chọn ngày trong ba ngày phục vụ gần nhất.', 400);
  }
}

async function selectedZone(db, areaId, branchId) {
  if (!uuidPattern.test(String(areaId))) {
    throw new DomainError('DELIVERY_ZONE_UNAVAILABLE', 'Chọn khu vực giao hàng đang phục vụ.', 409);
  }
  const { rows: [zone] } = await db.query(
    `SELECT z.id, z.name, z.branch_id, z.district_name, z.ward_keywords
     FROM public.delivery_zones z JOIN public.branches b ON b.id = z.branch_id
     WHERE z.id = $1 AND z.active AND b.active AND ($2::text IS NULL OR z.branch_id = $2)`,
    [areaId, branchId ?? null]
  );
  if (!zone) throw new DomainError('DELIVERY_ZONE_UNAVAILABLE', 'Khu vực giao hàng đã thay đổi.', 409);
  return zone;
}

async function readSlots(db, branchId, date) {
  validateDate(date);
  const { rows } = await db.query(
    `SELECT t.id, t.label, t.default_capacity, t.surcharge_vnd,
      ($2::date + t.start_time) AT TIME ZONE 'Asia/Ho_Chi_Minh' AS starts_at,
      ($2::date + t.end_time) AT TIME ZONE 'Asia/Ho_Chi_Minh' AS ends_at,
      ($2::date + t.start_time - make_interval(mins => t.cutoff_minutes))
        AT TIME ZONE 'Asia/Ho_Chi_Minh' AS cutoff_at,
      ((c.id IS NULL AND t.default_capacity > 0) OR
        (c.id IS NOT NULL AND NOT c.is_closed AND c.booked_count < c.capacity)) AS has_capacity
     FROM public.delivery_slot_templates t
     LEFT JOIN public.delivery_slot_capacities c ON
       c.branch_id=t.branch_id AND c.service_date=$2::date AND c.slot_template_id=t.id
     LEFT JOIN public.branch_blackout_dates b ON b.branch_id=t.branch_id AND b.blackout_date=$2::date
     WHERE t.branch_id=$1 AND t.active AND (b.id IS NULL
       OR (b.closed_slots IS NOT NULL AND NOT (t.id = ANY(b.closed_slots))))
     ORDER BY t.start_time, t.sort_order, t.id`,
    [branchId, date]
  );
  return rows.map((row) => ({
    id: date + ':' + row.id,
    label: row.label,
    templateId: row.id,
    startsAt: row.starts_at,
    endsAt: row.ends_at,
    cutoffAt: row.cutoff_at,
    available: row.has_capacity && row.cutoff_at.getTime() > Date.now(),
    limit: row.default_capacity,
    surchargeVnd: row.surcharge_vnd,
  }));
}

export function mountDelivery(router, pool, wrap, resolveSession) {
  router.get('/delivery/areas', wrap(async (req, res) => {
    const branchId = req.query.branchId;
    if (branchId != null && typeof branchId !== 'string') {
      throw new DomainError('BRANCH_NOT_FOUND', 'Chi nhánh không hợp lệ.', 400);
    }
    const { rows: areas } = await pool.query(
      `SELECT z.id, z.name, z.active FROM public.delivery_zones z JOIN public.branches b ON b.id=z.branch_id
       WHERE z.active AND b.active AND (($1::text IS NULL AND b.is_default) OR b.id=$1)
       ORDER BY z.sort_order, z.name`,
      [branchId ?? null]
    );
    res.json({ areas });
  }));

  router.post('/delivery/verify-address', wrap(async (req, res) => {
    const session = await resolveSession(pool, req, false);
    const zone = await selectedZone(pool, req.body?.areaId,req.body?.branchId);
    const address = String(req.body?.address ?? '').trim();
    if (address.length < 10 || address.length > 300) {
      throw new DomainError('INVALID_RECIPIENT', 'Bổ sung số nhà, đường và phường của địa chỉ giao.', 400);
    }
    const normalized = normalizeAddress(address);
    if (!addressMatchesZone(address,zone)) {
      return res.json({ status: 'out_of_zone', message: 'Địa chỉ chưa khớp khu vực đã chọn. Hãy kiểm tra phường hoặc chọn lại khu vực.' });
    }
    const {rows:neighborZones}=await pool.query('SELECT id,name,district_name,ward_keywords FROM public.delivery_zones WHERE branch_id=$1 AND active=true',[zone.branch_id]);
    if(neighborZones.some(other=>other.id!==zone.id&&addressMatchesZone(address,other)))throw new DomainError('DELIVERY_ZONE_AMBIGUOUS','Địa chỉ khớp nhiều vùng. Bổ sung tên phường/xã cụ thể hoặc liên hệ cửa hàng.',409);
    const { rows: [verification] } = await pool.query(
      `INSERT INTO public.address_verifications (customer_session_id, raw_address, normalized_address,
         confidence, delivery_zone_id, branch_id, expires_at)
       VALUES ($1,$2,$3,'exact',$4,$5,now()+interval '30 minutes')
       RETURNING id, expires_at`,
      [session.id, address, normalized, zone.id, zone.branch_id]
    );
    res.json({ status: 'verified', areaId: zone.id, address,
      verificationId: verification.id, expiresAt: verification.expires_at });
  }));

  router.get('/delivery/slots', wrap(async (req, res) => {
    const zone = await selectedZone(pool, req.query.areaId);
    const slots = await readSlots(pool, zone.branch_id, req.query.date);
    res.json({ slots: slots.map(({ id, label, startsAt, endsAt, cutoffAt, available, surchargeVnd }) =>
      ({ id, label, startsAt, endsAt, cutoffAt, available, surchargeVnd })) });
  }));
}

export async function validateDelivery(db, { input, sessionId, branchId, address }) {
  if (!input || !uuidPattern.test(String(input.verificationId))) {
    throw new DomainError('ADDRESS_VERIFICATION_EXPIRED', 'Xác minh địa chỉ và chọn giờ giao trước khi đặt.', 409);
  }
  const zone = await selectedZone(db, input.areaId, branchId);
  const { rows: [verification] } = await db.query(
    `SELECT id, normalized_address, expires_at FROM public.address_verifications
     WHERE id=$1 AND customer_session_id=$2 AND delivery_zone_id=$3 AND branch_id=$4
       AND confidence='exact' AND expires_at>clock_timestamp()`,
    [input.verificationId, sessionId, zone.id, branchId]
  );
  if (!verification || !addressMatchesZone(verification.normalized_address,zone) || (address != null && verification.normalized_address !== normalizeAddress(address))) {
    throw new DomainError('ADDRESS_VERIFICATION_EXPIRED', 'Địa chỉ đã thay đổi hoặc hết hạn xác minh. Hãy kiểm tra lại.', 409);
  }
  const date = String(input.slotId ?? '').split(':')[0];
  if (![0, 1, 2].some((offset) => date === serviceDate(offset))) {
    throw new DomainError('DELIVERY_SLOT_UNAVAILABLE', 'Chọn lại một khung giờ còn chỗ.', 409);
  }
  const slots = await readSlots(db, branchId, date);
  const slot = slots.find((row) => row.id === input.slotId);
  if (!slot?.available) {
    throw new DomainError('DELIVERY_SLOT_UNAVAILABLE', 'Khung giờ này vừa hết chỗ. Hãy chọn giờ khác.', 409);
  }
  return {
    areaId: zone.id, areaName: zone.name, slotId: slot.id, verificationId: verification.id,
    expiresAt: verification.expires_at, startsAt: slot.startsAt, endsAt: slot.endsAt,
    surchargeVnd: slot.surchargeVnd, serviceDate: date, templateId: slot.templateId, limit: slot.limit,
  };
}

export async function reserveDeliverySlot(db, branchId, delivery) {
  await db.query(
    `INSERT INTO public.delivery_slot_capacities (branch_id, service_date, slot_template_id, capacity)
     VALUES ($1,$2,$3,$4) ON CONFLICT (branch_id, service_date, slot_template_id) DO NOTHING`,
    [branchId, delivery.serviceDate, delivery.templateId, delivery.limit]
  );
  const { rows: [slot] } = await db.query(
    `UPDATE public.delivery_slot_capacities c
      SET booked_count=c.booked_count+1, updated_at=now()
      FROM public.delivery_slot_templates t
      WHERE c.branch_id=$1 AND c.service_date=$2 AND c.slot_template_id=$3
        AND NOT c.is_closed AND c.booked_count<c.capacity
        AND t.id=c.slot_template_id AND t.branch_id=c.branch_id AND t.active
        AND ((c.service_date + t.start_time - make_interval(mins => t.cutoff_minutes))
          AT TIME ZONE 'Asia/Ho_Chi_Minh') > clock_timestamp()
        AND NOT EXISTS (SELECT 1 FROM public.branch_blackout_dates b
          WHERE b.branch_id=c.branch_id AND b.blackout_date=c.service_date
            AND (b.closed_slots IS NULL OR t.id=ANY(b.closed_slots)))
      RETURNING c.id`,
    [branchId, delivery.serviceDate, delivery.templateId]
  );
  if (!slot) {
    throw new DomainError('DELIVERY_SLOT_UNAVAILABLE', 'Khung giờ này vừa hết chỗ. Hãy chọn giờ khác.', 409);
  }
  return slot.id;
}

export async function releaseDeliverySlot(db, slotId) {
  if (slotId) await db.query(
    `UPDATE public.delivery_slot_capacities SET booked_count=booked_count-1, updated_at=now()
     WHERE id=$1 AND booked_count>0`, [slotId]
  );
}
