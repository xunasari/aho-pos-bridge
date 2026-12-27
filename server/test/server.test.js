import assert from 'node:assert/strict';
import test from 'node:test';
import { buildDbConfigFromEnv, resolveDbSchema } from '../src/database.js';
import { createPosServer } from '../src/server.js';

function createMockDb() {
  const queries = [];
  const branches = [
    {
      id: '0e8715e7-ccf7-4e26-8bd0-4bd8572f9fd1',
      restaurant_code: 'KARBALA_HOTEL',
      branch_code: 'karbala-hotel',
      name: 'Grand Oasis Hotel Restaurant (Karbala)',
      hotel_integration_enabled: true,
      is_active: true,
    },
    {
      id: '11111111-1111-4111-8111-111111111103',
      restaurant_code: 'DUHOK_BRANCH',
      branch_code: 'duhok-branch',
      name: 'Duhok Standalone Restaurant Branch',
      hotel_integration_enabled: false,
      is_active: true,
    },
  ];
  const users = [
    {
      id: 'usr-kh-1',
      restaurant_id: '0e8715e7-ccf7-4e26-8bd0-4bd8572f9fd1',
      full_name: 'Karbala Cashier',
      username: 'cashier',
      password: '123',
      role: 'cashier',
      phone: '0780',
      email: null,
      is_active: true,
    },
    {
      id: 'usr-dk-1',
      restaurant_id: '11111111-1111-4111-8111-111111111103',
      full_name: 'Duhok Cashier',
      username: 'cashier',
      password: '123',
      role: 'cashier',
      phone: '0750',
      email: null,
      is_active: true,
    },
  ];
  const tables = [
    { id: 'tbl-kh-5', restaurant_id: '0e8715e7-ccf7-4e26-8bd0-4bd8572f9fd1', table_number: 5, status: 'occupied' },
  ];
  const orders = [
    {
      id: 'ord-kh-100',
      restaurant_id: '0e8715e7-ccf7-4e26-8bd0-4bd8572f9fd1',
      table_id: 'tbl-kh-5',
      order_number: 100,
      status: 'Open',
      subtotal: 45,
      discount: 0,
      total: 45,
      payment_status: 'Unpaid',
      payment_method: null,
      notes: null,
      charged_to_room: false,
      hotel_room_number: null,
      hotel_folio_id: null,
      hotel_charge_ref: null,
    },
  ];
  const purchases = [
    { id: 'pur-kh-1', restaurant_id: '0e8715e7-ccf7-4e26-8bd0-4bd8572f9fd1', item_name: 'Rice', total_price: 100, paid: false, purchase_date: new Date().toISOString() },
    { id: 'pur-dk-1', restaurant_id: '11111111-1111-4111-8111-111111111103', item_name: 'Lamb', total_price: 250, paid: false, purchase_date: new Date().toISOString() },
  ];

  async function runQuery(text, params = []) {
    queries.push({ text, params });
    const upper = text.trim().toUpperCase();

    if (upper === 'BEGIN' || upper === 'COMMIT' || upper === 'ROLLBACK') {
      return { rows: [], rowCount: 0 };
    }

    if (upper.includes('FROM POS.RESTAURANTS')) {
      const arg = String(params[0] ?? '').toLowerCase();
      const match = branches.find(
        (b) =>
          b.id.toLowerCase() === arg ||
          b.branch_code.toLowerCase() === arg ||
          b.restaurant_code.toLowerCase() === arg
      );
      return { rows: match ? [match] : [], rowCount: match ? 1 : 0 };
    }

    if (upper.includes('FROM POS.USERS')) {
      const [uname, pwd, rid] = params;
      const match = users.find(
        (u) => u.username === uname && u.password === pwd && u.restaurant_id === rid && u.is_active
      );
      return { rows: match ? [match] : [], rowCount: match ? 1 : 0 };
    }

    if (upper.includes('FROM POS.PURCHASES') && upper.includes('ORDER BY')) {
      const rid = params[0];
      const rows = purchases.filter((p) => p.restaurant_id === rid);
      return { rows, rowCount: rows.length };
    }

    if (upper.includes('FROM POS.PURCHASES') && upper.includes('COALESCE(SUM')) {
      const rid = params[0];
      const sum = purchases
        .filter((p) => p.restaurant_id === rid)
        .reduce((s, p) => s + p.total_price, 0);
      return { rows: [{ total: sum }], rowCount: 1 };
    }

    if (upper.includes('FROM POS.ORDERS') && upper.includes('COALESCE(SUM')) {
      return { rows: [{ total: 500 }], rowCount: 1 };
    }

    if (upper.includes('FROM POS.EXPENSES') && upper.includes('COALESCE(SUM')) {
      return { rows: [{ total: 20 }], rowCount: 1 };
    }

    if (upper.includes('FROM POS.SUPPLIER_PAYMENTS')) {
      return { rows: [{ total: 0 }], rowCount: 1 };
    }

    if (upper.includes('FROM POS.RESTAURANT_TABLES') && upper.includes('TABLE_NUMBER')) {
      const [rid, tNum] = params;
      const t = tables.find((x) => x.restaurant_id === rid && x.table_number === Number(tNum));
      return { rows: t ? [t] : [], rowCount: t ? 1 : 0 };
    }

    if (upper.includes('FROM POS.ORDERS') && upper.includes('FOR UPDATE')) {
      const [rid, tid] = params;
      const o = orders.find((x) => x.restaurant_id === rid && (x.table_id === tid || x.id === rid));
      return { rows: o ? [o] : [], rowCount: o ? 1 : 0 };
    }

    if (upper.includes('FROM POS.ORDER_ITEMS')) {
      return { rows: [{ subtotal: 45 }], rowCount: 1 };
    }

    if (upper.startsWith('UPDATE POS.ORDERS')) {
      const order = orders[0];
      order.status = 'Completed';
      order.payment_status = 'Paid';
      order.payment_method = 'Room Charge';
      order.charged_to_room = true;
      order.hotel_room_number = params[2];
      order.hotel_folio_id = params[3];
      order.hotel_charge_ref = params[4];
      return { rows: [order], rowCount: 1 };
    }

    if (upper.startsWith('UPDATE POS.RESTAURANT_TABLES')) {
      tables[0].status = 'empty';
      return { rows: [tables[0]], rowCount: 1 };
    }

    return { rows: [], rowCount: 1 };
  }

  return {
    queries,
    orders,
    tables,
    async query(text, params) {
      return runQuery(text, params);
    },
    async connect() {
      return {
        query: runQuery,
        release() {},
      };
    },
  };
}

test('buildDbConfigFromEnv and resolveDbSchema handle Supabase DATABASE_URL and local LAN fallback', () => {
  const cloud = buildDbConfigFromEnv({
    DATABASE_URL:
      'postgresql://postgres.xetwdxvoisypyzgylkeb:secret@aws-0-eu-central-1.pooler.supabase.com:6543/postgres?sslmode=require',
  });
  assert.ok(cloud.connectionString.includes('pooler.supabase.com'));
  assert.deepEqual(cloud.ssl, { rejectUnauthorized: false });
  assert.equal(resolveDbSchema({ DATABASE_URL: cloud.connectionString }), 'pos');

  const local = buildDbConfigFromEnv({
    DB_HOST: '127.0.0.1',
    DB_PORT: '5433',
    DB_NAME: 'aho_rest',
    DB_USER: 'postgres',
    DB_PASSWORD: 'local_password',
  });
  assert.equal(local.connectionString, undefined);
  assert.equal(local.host, '127.0.0.1');
  assert.equal(local.port, 5433);
  assert.equal(local.ssl, undefined);
  assert.equal(resolveDbSchema({ DB_HOST: '127.0.0.1' }), 'public');
});

test('multi-branch login, restaurant_id scoping on purchases/summary, and Hotel API bridge 403 vs 200 guard', async () => {
  const mockDb = createMockDb();
  const bridgeCalls = [];

  const app = await createPosServer({
    db: mockDb,
    schema: 'pos',
    logger: false,
    authSecret: 'test-secret',
    hotelApiBaseUrl: 'https://hotel-demo.example.com',
    hotelServiceToken: 'bridge-secret-123',
    fetchImpl: async (url, init) => {
      bridgeCalls.push({ url, init });
      if (String(url).includes('/api/pos/rooms')) {
        return {
          ok: true,
          status: 200,
          async json() {
            return {
              rooms: [{ roomNumber: '104', guestName: 'Abbas Al-Kadhimi', status: 'occupied' }],
            };
          },
        };
      }
      return {
        ok: true,
        status: 200,
        async json() {
          return {
            alreadyCharged: false,
            folio: { id: 'fol_104_1', grandTotal: 165 },
            room: { roomNumber: '104', status: 'occupied' },
          };
        },
      };
    },
  });

  // 1. Login to standalone Duhok branch -> token issued, hotel_integration_enabled = false
  const duhokLogin = await app.inject({
    method: 'POST',
    url: '/api/auth/login',
    payload: { username: 'cashier', password: '123', branch_code: 'duhok-branch' },
  });
  assert.equal(duhokLogin.statusCode, 200);
  const duhokBody = duhokLogin.json();
  assert.equal(duhokBody.branch.branch_code, 'duhok-branch');
  assert.equal(duhokBody.branch.hotel_integration_enabled, false);

  // Duhok purchases only see Duhok's purchase ($250 Lamb), never Karbala Hotel's ($100 Rice)
  const duhokPurchases = await app.inject({
    method: 'GET',
    url: '/api/purchases',
    headers: { authorization: `Bearer ${duhokBody.token}` },
  });
  assert.equal(duhokPurchases.statusCode, 200);
  assert.equal(duhokPurchases.json().purchases.length, 1);
  assert.equal(duhokPurchases.json().purchases[0].item_name, 'Lamb');

  // Standalone Duhok branch is strictly blocked (403) from Hotel room lookup and room-charging
  const blockedRooms = await app.inject({
    method: 'GET',
    url: '/api/hotel/rooms?status=occupied',
    headers: { authorization: `Bearer ${duhokBody.token}` },
  });
  assert.equal(blockedRooms.statusCode, 403);

  const blockedCharge = await app.inject({
    method: 'POST',
    url: '/api/hotel/charge-room',
    headers: { authorization: `Bearer ${duhokBody.token}` },
    payload: { roomNumber: '104', tableNumber: 5 },
  });
  assert.equal(blockedCharge.statusCode, 403);
  assert.equal(bridgeCalls.length, 0);

  // 2. Login to Karbala In-Hotel branch -> hotel_integration_enabled = true
  const hotelLogin = await app.inject({
    method: 'POST',
    url: '/api/auth/login',
    payload: { username: 'cashier', password: '123', branch_code: 'karbala-hotel' },
  });
  assert.equal(hotelLogin.statusCode, 200);
  const hotelBody = hotelLogin.json();
  assert.equal(hotelBody.branch.hotel_integration_enabled, true);

  const hotelRooms = await app.inject({
    method: 'GET',
    url: '/api/hotel/rooms?status=occupied',
    headers: { authorization: `Bearer ${hotelBody.token}` },
  });
  assert.equal(hotelRooms.statusCode, 200);
  assert.equal(hotelRooms.json().rooms[0].roomNumber, '104');

  const chargeRes = await app.inject({
    method: 'POST',
    url: '/api/hotel/charge-room',
    headers: { authorization: `Bearer ${hotelBody.token}` },
    payload: { roomNumber: '104', tableNumber: 5 },
  });
  assert.equal(chargeRes.statusCode, 200);
  const chargeJson = chargeRes.json();
  assert.equal(chargeJson.success, true);
  assert.equal(chargeJson.order.charged_to_room, true);
  assert.equal(chargeJson.order.hotel_room_number, '104');
  assert.equal(chargeJson.order.hotel_folio_id, 'fol_104_1');
  assert.equal(mockDb.tables[0].status, 'empty');
  assert.equal(bridgeCalls[1].init.headers['x-hotel-service-token'], 'bridge-secret-123');
});
