import cors from '@fastify/cors';
import multipart from '@fastify/multipart';
import fastifyStatic from '@fastify/static';
import websocket from '@fastify/websocket';
import { createHmac, randomUUID, timingSafeEqual } from 'node:crypto';
import { mkdir, writeFile } from 'node:fs/promises';
import { isIP } from 'node:net';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import dotenv from 'dotenv';
import Fastify from 'fastify';
import { db as defaultDb, resolveDbSchema } from './database.js';

dotenv.config();

const menuUploadDirectory = path.resolve('uploads', 'menu');
const restaurantUploadDirectory = path.resolve('uploads', 'restaurant');
const maxMenuImageBytes = 5 * 1024 * 1024;

export class RequestError extends Error {
  constructor(message, statusCode = 400) {
    super(message);
    this.statusCode = statusCode;
  }
}

const readNumber = (value, fieldName) => {
  if (typeof value !== 'number' || !Number.isFinite(value)) {
    throw new RequestError(`${fieldName} must be a number.`);
  }
  return value;
};

const readName = (value, fieldName = 'name') => {
  if (typeof value !== 'string' || value.trim().length === 0) {
    throw new RequestError(`${fieldName} must not be empty.`);
  }
  return value.trim();
};

const printerResponsibilities = new Set(['FOOD', 'DRINK', 'HOOKAH', 'RECEIPT', 'REPORT']);
const hasOwn = (value, property) => Object.prototype.hasOwnProperty.call(value, property);

const readPrinterPayload = (body, { requireAll = false } = {}) => {
  if (body === null || typeof body !== 'object' || Array.isArray(body)) {
    throw new RequestError('Printer data is required.');
  }

  const result = {};
  const fields = ['name', 'ip_address', 'port', 'is_active', 'responsibilities'];

  if (!requireAll && !fields.some((field) => hasOwn(body, field))) {
    throw new RequestError('At least one printer field is required.');
  }

  if (requireAll || hasOwn(body, 'name')) {
    result.name = readName(body.name);
  }

  if (requireAll || hasOwn(body, 'ip_address')) {
    if (typeof body.ip_address !== 'string' || isIP(body.ip_address.trim()) !== 4) {
      throw new RequestError('ip_address must be a valid IPv4 address.');
    }
    result.ipAddress = body.ip_address.trim();
  }

  if (requireAll || hasOwn(body, 'port')) {
    if (!Number.isInteger(body.port) || body.port < 1 || body.port > 65535) {
      throw new RequestError('port must be an integer from 1 through 65535.');
    }
    result.port = body.port;
  }

  if (requireAll || hasOwn(body, 'is_active')) {
    if (typeof body.is_active !== 'boolean') {
      throw new RequestError('is_active must be a boolean.');
    }
    result.isActive = body.is_active;
  }

  if (requireAll || hasOwn(body, 'responsibilities')) {
    if (!Array.isArray(body.responsibilities)) {
      throw new RequestError('responsibilities must be an array.');
    }

    const responsibilities = body.responsibilities.map((responsibility) => {
      if (typeof responsibility !== 'string' || !printerResponsibilities.has(responsibility)) {
        throw new RequestError('Each responsibility must be FOOD, DRINK, HOOKAH, RECEIPT, or REPORT.');
      }
      return responsibility;
    });

    if (new Set(responsibilities).size !== responsibilities.length) {
      throw new RequestError('responsibilities must not contain duplicates.');
    }

    result.responsibilities = responsibilities;
  }

  return result;
};

const readImageType = (bytes) => {
  if (bytes.length >= 8 && bytes.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))) {
    return { extension: 'png', contentType: 'image/png' };
  }
  if (bytes.length >= 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) {
    return { extension: 'jpg', contentType: 'image/jpeg' };
  }
  if (bytes.length >= 12 && bytes.subarray(0, 4).toString('ascii') === 'RIFF' && bytes.subarray(8, 12).toString('ascii') === 'WEBP') {
    return { extension: 'webp', contentType: 'image/webp' };
  }
  throw new RequestError('Only JPEG, PNG, and WebP image files are accepted.');
};

const readQuantity = (value, fieldName) => {
  const quantity = readNumber(value, fieldName);
  if (!Number.isInteger(quantity) || quantity < 0) {
    throw new RequestError(`${fieldName} must be a non-negative integer.`);
  }
  return quantity;
};

const selectedOrderItems = (items) => {
  if (!Array.isArray(items)) {
    throw new RequestError('items must be an array.');
  }

  const selectedItems = [];
  for (const item of items) {
    if (item === null || typeof item !== 'object' || Array.isArray(item)) {
      throw new RequestError('Each item must be an object.');
    }
    if (typeof item.id !== 'string' || item.id.length === 0) {
      throw new RequestError('Each item must include an id.');
    }

    const priceTypes = [
      ['normal', 'normal_count', 'price_normal'],
      ['special', 'special_count', 'price_special'],
      ['vip', 'vip_count', 'price_vip'],
    ];

    for (const [priceType, countField, priceField] of priceTypes) {
      const quantity = readQuantity(item[countField] ?? 0, countField);
      if (quantity === 0) continue;
      selectedItems.push({
        menuItemId: item.id,
        priceType,
        quantity,
        unitPrice: readNumber(item[priceField], priceField),
      });
    }
  }
  return selectedItems;
};

const changedOrderItems = (items) => {
  if (!Array.isArray(items)) {
    throw new RequestError('items must be an array.');
  }

  const result = [];
  const itemKeys = new Set();

  for (const item of items) {
    if (item === null || typeof item !== 'object' || Array.isArray(item)) {
      throw new RequestError('Each item must be an object.');
    }
    if (typeof item.menuItemId !== 'string' || item.menuItemId.length === 0) {
      throw new RequestError('Each item must include a menuItemId.');
    }
    if (!['normal', 'special', 'vip'].includes(item.priceType)) {
      throw new RequestError('priceType must be normal, special, or vip.');
    }

    const quantity = readQuantity(item.count, 'count');
    const unitPrice = readNumber(item.price, 'price');
    if (quantity === 0) continue;

    const key = `${item.menuItemId}:${item.priceType}`;
    if (itemKeys.has(key)) {
      throw new RequestError('Each menu item and price type pair may appear only once.');
    }

    itemKeys.add(key);
    result.push({
      menuItemId: item.menuItemId,
      priceType: item.priceType,
      quantity,
      unitPrice,
      key,
    });
  }
  return result;
};

const printedItemUpdates = (items) => {
  if (!Array.isArray(items) || items.length === 0) {
    throw new RequestError('items must be a non-empty array.');
  }

  const itemIds = new Set();
  return items.map((item) => {
    if (item === null || typeof item !== 'object' || Array.isArray(item)) {
      throw new RequestError('Each item must be an object.');
    }
    if (typeof item.orderItemId !== 'string' || item.orderItemId.length === 0) {
      throw new RequestError('Each item must include an orderItemId.');
    }
    if (itemIds.has(item.orderItemId)) {
      throw new RequestError('Each order item may be acknowledged only once per request.');
    }
    itemIds.add(item.orderItemId);
    return {
      orderItemId: item.orderItemId,
      printedQuantity: readQuantity(item.printedQuantity, 'printedQuantity'),
    };
  });
};

const accountBusinessRange = () => {
  const now = new Date();
  const businessDate = new Date(
    now.getFullYear(),
    now.getMonth(),
    now.getDate() - (now.getHours() < 5 ? 1 : 0)
  );
  const start = new Date(businessDate.getFullYear(), businessDate.getMonth(), businessDate.getDate(), 5);
  const end = new Date(start.getTime() + 24 * 60 * 60 * 1000);
  return { start, end };
};

const aggregateNumber = (row) => Number(row?.total ?? 0) || 0;

const reportRange = (query) => {
  const start = query?.start;
  const end = query?.end;
  if (typeof start !== 'string' || typeof end !== 'string' || start.length === 0 || end.length === 0) {
    throw new RequestError('start and end query parameters are required.');
  }
  const startDate = new Date(start);
  const endDate = new Date(end);
  if (Number.isNaN(startDate.getTime()) || Number.isNaN(endDate.getTime()) || startDate >= endDate) {
    throw new RequestError('start and end must be valid chronological ISO date values.');
  }
  return { start, end };
};

const readPurchase = (body) => {
  if (body === null || typeof body !== 'object' || Array.isArray(body)) {
    throw new RequestError('Purchase data is required.');
  }
  if (typeof body.item_name !== 'string' || body.item_name.trim().length === 0) {
    throw new RequestError('item_name is required.');
  }
  if (typeof body.purchase_date !== 'string' || body.purchase_date.trim().length === 0) {
    throw new RequestError('purchase_date is required.');
  }
  if (typeof body.paid !== 'boolean') throw new RequestError('paid must be a boolean.');

  return {
    supplierName: typeof body.supplier_name === 'string' ? body.supplier_name : null,
    itemName: body.item_name.trim(),
    category: typeof body.category === 'string' ? body.category : null,
    quantity: readNumber(body.quantity, 'quantity'),
    unit: typeof body.unit === 'string' ? body.unit : null,
    unitPrice: readNumber(body.unit_price, 'unit_price'),
    totalPrice: readNumber(body.total_price, 'total_price'),
    paid: body.paid,
    purchaseDate: body.purchase_date,
    notes: typeof body.notes === 'string' ? body.notes : null,
  };
};

const localUserColumns = 'id, restaurant_id, full_name, username, role, phone, email, is_active, created_at';

const readLocalUser = (body) => {
  if (body === null || typeof body !== 'object' || Array.isArray(body)) {
    throw new RequestError('User data is required.');
  }

  const fields = ['full_name', 'username', 'password', 'phone'];
  for (const field of fields) {
    if (typeof body[field] !== 'string') {
      throw new RequestError(`${field} must be a string.`);
    }
  }
  if (!['manager', 'cashier', 'waiter'].includes(body.role)) {
    throw new RequestError('role must be manager, cashier, or waiter.');
  }

  return {
    fullName: body.full_name,
    username: body.username,
    password: body.password,
    phone: body.phone,
    role: body.role,
  };
};

function signPosToken(payload, secret) {
  const encodedPayload = Buffer.from(JSON.stringify(payload), 'utf8').toString('base64url');
  const sig = createHmac('sha256', secret).update(encodedPayload).digest('base64url');
  return `${encodedPayload}.${sig}`;
}

function verifyPosToken(token, secret) {
  if (typeof token !== 'string' || !token.includes('.')) return null;
  const parts = token.split('.');
  if (parts.length !== 2) return null;
  const [encodedPayload, sig] = parts;
  const expectedSig = createHmac('sha256', secret).update(encodedPayload).digest('base64url');
  const sigBuf = Buffer.from(sig, 'utf8');
  const expBuf = Buffer.from(expectedSig, 'utf8');
  if (sigBuf.length !== expBuf.length || !timingSafeEqual(sigBuf, expBuf)) {
    return null;
  }
  try {
    const parsed = JSON.parse(Buffer.from(encodedPayload, 'base64url').toString('utf8'));
    if (parsed.exp && Date.now() > Number(parsed.exp)) return null;
    return parsed;
  } catch {
    return null;
  }
}

export async function createPosServer(options = {}) {
  const db = options.db ?? defaultDb;
  const dbSchema = options.schema ?? resolveDbSchema();
  const fetchImpl = options.fetchImpl ?? globalThis.fetch;
  const authSecret =
    options.authSecret ??
    process.env.POS_AUTH_SECRET ??
    process.env.HOTEL_SERVICE_TOKEN ??
    'aho-pos-dev-secret';
  const authRequired =
    (options.authRequired ?? (process.env.POS_AUTH_REQUIRED === 'true'));
  const defaultBranchCode =
    options.defaultBranchCode ?? (process.env.DEFAULT_BRANCH_CODE?.trim() || 'karbala-hotel');
  const defaultRestaurantId =
    options.defaultRestaurantId ?? (process.env.DEFAULT_RESTAURANT_ID?.trim() || null);
  const hotelApiBaseUrl =
    (options.hotelApiBaseUrl ?? process.env.HOTEL_API_BASE_URL ?? '').trim().replace(/\/+$/, '');
  const hotelServiceToken =
    (options.hotelServiceToken ?? process.env.HOTEL_SERVICE_TOKEN ?? '').trim();

  if (!/^[a-zA-Z_][a-zA-Z0-9_]*$/.test(dbSchema)) {
    throw new Error(`Invalid DB schema name: ${dbSchema}`);
  }
  const tbl = (name) => `${dbSchema}.${name}`;

  await mkdir(menuUploadDirectory, { recursive: true });
  await mkdir(restaurantUploadDirectory, { recursive: true });

  const printerSelect = `
    SELECT p.id, p.name, p.ip_address, p.port, p.is_active, p.created_at, p.updated_at,
           COALESCE(
             array_agg(pr.responsibility ORDER BY pr.responsibility)
             FILTER (WHERE pr.responsibility IS NOT NULL),
             ARRAY[]::text[]
           ) AS responsibilities
    FROM ${tbl('printers')} p
    LEFT JOIN ${tbl('printer_responsibilities')} pr ON pr.printer_id = p.id
    WHERE p.restaurant_id = $1
    GROUP BY p.id
    ORDER BY p.name
  `;

  const purchaseColumns = `id, restaurant_id, supplier_id, supplier_name, item_name, category, quantity, unit,
    unit_price, total_price, paid, purchase_date, notes, created_at`;

  const app = Fastify({
    logger: options.logger ?? true,
  });

  await app.register(cors, {
    origin: true,
  });

  await app.register(websocket);
  await app.register(multipart, {
    limits: {
      files: 1,
      fileSize: maxMenuImageBytes,
    },
  });
  await app.register(fastifyStatic, {
    root: menuUploadDirectory,
    prefix: '/uploads/menu/',
  });
  await app.register(fastifyStatic, {
    root: restaurantUploadDirectory,
    prefix: '/uploads/restaurant/',
    decorateReply: false,
  });

  // WebSocket clients mapped to their authenticated/scoped restaurantId
  const tableRealtimeClients = new Map();

  const broadcastTablesChanged = (restaurantId, tableNumber) => {
    const message = JSON.stringify({
      type: 'tables.changed',
      restaurantId,
      ...(tableNumber === undefined ? {} : { tableNumber }),
    });

    for (const [socket, socketRestaurantId] of tableRealtimeClients.entries()) {
      if (socketRestaurantId !== restaurantId) continue;
      try {
        socket.send(message, (error) => {
          if (error) {
            tableRealtimeClients.delete(socket);
          }
        });
      } catch {
        tableRealtimeClients.delete(socket);
      }
    }
  };

  async function lookupBranch({ restaurantId, branchCode }, queryRunner = db) {
    if (restaurantId) {
      const res = await queryRunner.query(
        `SELECT id, restaurant_code, branch_code, name, hotel_integration_enabled, is_active
         FROM ${tbl('restaurants')}
         WHERE id = $1 AND is_active = true
         LIMIT 1`,
        [restaurantId]
      );
      return res.rows[0] ?? null;
    }

    if (branchCode) {
      const res = await queryRunner.query(
        `SELECT id, restaurant_code, branch_code, name, hotel_integration_enabled, is_active
         FROM ${tbl('restaurants')}
         WHERE (LOWER(branch_code) = LOWER($1) OR LOWER(restaurant_code) = LOWER($1))
           AND is_active = true
         LIMIT 1`,
        [branchCode.trim()]
      );
      return res.rows[0] ?? null;
    }

    return null;
  }

  function extractToken(request) {
    const authHeader = request.headers?.authorization;
    if (typeof authHeader === 'string' && authHeader.toLowerCase().startsWith('bearer ')) {
      return authHeader.slice(7).trim();
    }
    const headerToken = request.headers?.['x-pos-token'];
    if (typeof headerToken === 'string' && headerToken.trim()) {
      return headerToken.trim();
    }
    const queryToken = request.query?.token;
    if (typeof queryToken === 'string' && queryToken.trim()) {
      return queryToken.trim();
    }
    return null;
  }

  async function resolveRestaurant(request, queryRunner = db) {
    const token = extractToken(request);
    if (token) {
      const verified = verifyPosToken(token, authSecret);
      if (!verified?.restaurantId) {
        throw new RequestError('Invalid or expired POS session token.', 401);
      }
      const branch = await lookupBranch({ restaurantId: verified.restaurantId }, queryRunner);
      if (!branch) {
        throw new RequestError('Branch for session token was not found or is inactive.', 403);
      }
      return {
        id: branch.id,
        branchCode: branch.branch_code ?? branch.restaurant_code,
        restaurantCode: branch.restaurant_code,
        name: branch.name,
        hotelIntegrationEnabled: Boolean(branch.hotel_integration_enabled),
        tokenClaims: verified,
      };
    }

    if (authRequired) {
      throw new RequestError('Authentication token is required.', 401);
    }

    const headerRestaurantId = request.headers?.['x-restaurant-id'] ?? request.query?.restaurantId;
    const headerBranchCode = request.headers?.['x-branch-code'] ?? request.query?.branchCode;

    const branch =
      (typeof headerRestaurantId === 'string' && headerRestaurantId.trim()
        ? await lookupBranch({ restaurantId: headerRestaurantId.trim() }, queryRunner)
        : typeof headerBranchCode === 'string' && headerBranchCode.trim()
          ? await lookupBranch({ branchCode: headerBranchCode.trim() }, queryRunner)
          : await lookupBranch(
              {
                restaurantId: defaultRestaurantId,
                branchCode: defaultBranchCode,
              },
              queryRunner
            ));

    if (!branch) {
      throw new RequestError('Target restaurant branch was not found.', 404);
    }

    return {
      id: branch.id,
      branchCode: branch.branch_code ?? branch.restaurant_code,
      restaurantCode: branch.restaurant_code,
      name: branch.name,
      hotelIntegrationEnabled: Boolean(branch.hotel_integration_enabled),
      tokenClaims: null,
    };
  }

  const printerErrorResponse = (error, reply, fallbackMessage) => {
    app.log.error(error);
    if (error instanceof RequestError) {
      reply.code(error.statusCode);
      return { success: false, message: error.message };
    }
    if (error?.code === '23505') {
      reply.code(409);
      return { success: false, message: 'A printer with this name already exists.' };
    }
    reply.code(500);
    return { success: false, message: fallbackMessage };
  };

  app.get('/ws', { websocket: true }, async (socket, request) => {
    try {
      const branch = await resolveRestaurant(request);
      tableRealtimeClients.set(socket, branch.id);
    } catch {
      socket.close(1008, 'Unauthorized branch context');
      return;
    }

    const removeClient = () => tableRealtimeClients.delete(socket);
    socket.on('close', removeClient);
    socket.on('error', removeClient);
  });

  app.get('/api/branches', async (_request, reply) => {
    try {
      const result = await db.query(
        `SELECT id, restaurant_code, branch_code, name, currency, language, hotel_integration_enabled
         FROM ${tbl('restaurants')}
         WHERE is_active = true
         ORDER BY name`
      );
      return { success: true, branches: result.rows };
    } catch (error) {
      app.log.error(error);
      reply.code(500);
      return { success: false, message: 'Failed to load branches.' };
    }
  });

  // =========================================================================
  // HOTEL API BRIDGE (IN-HOTEL BRANCH ONLY; 403 FOR STANDALONE BRANCHES)
  // =========================================================================
  app.get('/api/hotel/rooms', async (request, reply) => {
    try {
      const branch = await resolveRestaurant(request);
      if (!branch.hotelIntegrationEnabled) {
        reply.code(403);
        return {
          success: false,
          message: 'Hotel room integration is disabled for standalone branches.',
        };
      }
      if (!hotelApiBaseUrl || !hotelServiceToken) {
        reply.code(503);
        return {
          success: false,
          message: 'Hotel API bridge is not configured on this POS server.',
        };
      }

      const status = typeof request.query?.status === 'string' ? request.query.status : 'occupied';
      const upstream = await fetchImpl(
        `${hotelApiBaseUrl}/api/pos/rooms?status=${encodeURIComponent(status)}`,
        {
          method: 'GET',
          headers: {
            'x-hotel-service-token': hotelServiceToken,
          },
        }
      );
      const data = await upstream.json();
      if (!upstream.ok) {
        reply.code(upstream.status);
        return { success: false, message: data?.error || 'Failed to fetch hotel rooms.' };
      }

      return { success: true, rooms: data?.rooms ?? [] };
    } catch (error) {
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 502);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to connect to hotel API bridge.',
      };
    }
  });

  app.post('/api/hotel/charge-room', async (request, reply) => {
    let client;
    let transactionStarted = false;
    try {
      const branch = await resolveRestaurant(request);
      if (!branch.hotelIntegrationEnabled) {
        reply.code(403);
        return {
          success: false,
          message: 'Charging orders to hotel rooms is only allowed for the in-hotel restaurant branch.',
        };
      }
      if (!hotelApiBaseUrl || !hotelServiceToken) {
        reply.code(503);
        return {
          success: false,
          message: 'Hotel API bridge is not configured on this POS server.',
        };
      }

      const { roomNumber, tableNumber, orderId, notes } = request.body ?? {};
      const cleanRoomNumber = typeof roomNumber === 'string' ? roomNumber.trim() : '';
      if (!cleanRoomNumber) {
        throw new RequestError('roomNumber is required.');
      }

      client = await db.connect();
      await client.query('BEGIN');
      transactionStarted = true;

      let orderRow;
      let resolvedTableNumber = tableNumber ? Number(tableNumber) : null;

      if (typeof orderId === 'string' && orderId.trim()) {
        const orderRes = await client.query(
          `SELECT o.*, rt.table_number
           FROM ${tbl('orders')} o
           LEFT JOIN ${tbl('restaurant_tables')} rt ON rt.id = o.table_id
           WHERE o.id = $1 AND o.restaurant_id = $2
           FOR UPDATE OF o`,
          [orderId.trim(), branch.id]
        );
        orderRow = orderRes.rows[0];
        if (orderRow?.table_number) {
          resolvedTableNumber = Number(orderRow.table_number);
        }
      } else if (Number.isInteger(resolvedTableNumber) && resolvedTableNumber > 0) {
        const tableRes = await client.query(
          `SELECT id FROM ${tbl('restaurant_tables')}
           WHERE restaurant_id = $1 AND table_number = $2
           LIMIT 1 FOR UPDATE`,
          [branch.id, resolvedTableNumber]
        );
        if (tableRes.rows.length === 0) {
          throw new RequestError('Table was not found for this branch.', 404);
        }
        const orderRes = await client.query(
          `SELECT * FROM ${tbl('orders')}
           WHERE restaurant_id = $1 AND table_id = $2 AND status = 'Open'
           ORDER BY created_at DESC, id DESC
           LIMIT 1 FOR UPDATE`,
          [branch.id, tableRes.rows[0].id]
        );
        orderRow = orderRes.rows[0];
      } else {
        throw new RequestError('Either orderId or a positive tableNumber is required.');
      }

      if (!orderRow) {
        throw new RequestError('No matching open POS order found.', 404);
      }

      const itemsTotalsRes = await client.query(
        `SELECT COALESCE(SUM(total_price), 0) AS subtotal
         FROM ${tbl('order_items')}
         WHERE order_id = $1`,
        [orderRow.id]
      );
      const computedSubtotal = Number(itemsTotalsRes.rows[0]?.subtotal ?? orderRow.subtotal ?? 0);
      const discount = Number(orderRow.discount ?? 0);
      const totalAmount =
        Number(orderRow.total ?? 0) > 0
          ? Number(orderRow.total)
          : Math.max(0, computedSubtotal - discount);

      if (totalAmount <= 0) {
        throw new RequestError('Cannot charge a zero-balance order to a hotel room.');
      }

      const chargeRef = orderRow.hotel_charge_ref || `aho_${orderRow.id}`;
      const upstream = await fetchImpl(
        `${hotelApiBaseUrl}/api/rooms/${encodeURIComponent(cleanRoomNumber)}/pos-charge`,
        {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            'x-hotel-service-token': hotelServiceToken,
          },
          body: JSON.stringify({
            chargeRef,
            orderId: orderRow.id,
            tableNumber: resolvedTableNumber,
            totalAmount,
            title: `Restaurant Charge${resolvedTableNumber ? ` (Table ${resolvedTableNumber})` : ''}`,
            titleAr: `فاتورة مطعم الفندق${resolvedTableNumber ? ` (طاولة ${resolvedTableNumber})` : ''}`,
            notes: typeof notes === 'string' ? notes : orderRow.notes ?? null,
            branchCode: branch.branchCode,
          }),
        }
      );

      const bridgeData = await upstream.json();
      if (!upstream.ok) {
        throw new RequestError(
          bridgeData?.error || 'Hotel server rejected room charge.',
          upstream.status
        );
      }

      const updatedOrderRes = await client.query(
        `UPDATE ${tbl('orders')}
         SET status = 'Completed',
             payment_status = 'Paid',
             payment_method = 'Room Charge',
             subtotal = $1,
             total = $2,
             charged_to_room = TRUE,
             hotel_room_number = $3,
             hotel_folio_id = $4,
             hotel_charge_ref = $5,
             closed_at = COALESCE(closed_at, NOW())
         WHERE id = $6 AND restaurant_id = $7
         RETURNING id, restaurant_id, table_id, order_number, status, subtotal, discount, total,
                   payment_status, payment_method, charged_to_room, hotel_room_number,
                   hotel_folio_id, hotel_charge_ref, closed_at`,
        [
          computedSubtotal,
          totalAmount,
          cleanRoomNumber,
          bridgeData?.folio?.id ?? null,
          chargeRef,
          orderRow.id,
          branch.id,
        ]
      );

      if (orderRow.table_id) {
        await client.query(
          `UPDATE ${tbl('restaurant_tables')} SET status = 'empty' WHERE id = $1 AND restaurant_id = $2`,
          [orderRow.table_id, branch.id]
        );
      }

      await client.query('COMMIT');
      transactionStarted = false;
      broadcastTablesChanged(branch.id, resolvedTableNumber ?? undefined);

      return {
        success: true,
        alreadyCharged: Boolean(bridgeData?.alreadyCharged),
        order: updatedOrderRes.rows[0],
        folio: bridgeData?.folio ?? null,
        room: bridgeData?.room ?? null,
      };
    } catch (error) {
      if (transactionStarted) {
        await client.query('ROLLBACK');
      }
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to charge order to hotel room.',
      };
    } finally {
      client?.release();
    }
  });

  app.get('/api/printers', async (request, reply) => {
    try {
      const branch = await resolveRestaurant(request);
      const result = await db.query(printerSelect, [branch.id]);
      return { success: true, printers: result.rows };
    } catch (error) {
      return printerErrorResponse(error, reply, 'Failed to load printers.');
    }
  });

  app.post('/api/printers', async (request, reply) => {
    let client;
    let transactionStarted = false;

    try {
      const branch = await resolveRestaurant(request);
      const printer = readPrinterPayload(request.body, { requireAll: true });
      client = await db.connect();
      await client.query('BEGIN');
      transactionStarted = true;

      const result = await client.query(
        `INSERT INTO ${tbl('printers')} (restaurant_id, name, ip_address, port, is_active)
         VALUES ($1, $2, $3, $4, $5)
         RETURNING id, name, ip_address, port, is_active, created_at, updated_at`,
        [branch.id, printer.name, printer.ipAddress, printer.port, printer.isActive]
      );
      const created = result.rows[0];

      for (const responsibility of printer.responsibilities) {
        await client.query(
          `INSERT INTO ${tbl('printer_responsibilities')} (printer_id, responsibility) VALUES ($1, $2)`,
          [created.id, responsibility]
        );
      }

      await client.query('COMMIT');
      transactionStarted = false;
      reply.code(201);
      return {
        success: true,
        printer: { ...created, responsibilities: [...printer.responsibilities].sort() },
      };
    } catch (error) {
      if (transactionStarted) await client.query('ROLLBACK');
      return printerErrorResponse(error, reply, 'Failed to add printer.');
    } finally {
      client?.release();
    }
  });

  app.patch('/api/printers/:printerId', async (request, reply) => {
    const { printerId } = request.params;
    let client;
    let transactionStarted = false;

    try {
      const branch = await resolveRestaurant(request);
      const patch = readPrinterPayload(request.body);
      client = await db.connect();
      await client.query('BEGIN');
      transactionStarted = true;

      const existing = await client.query(
        `SELECT id, name, ip_address, port, is_active
         FROM ${tbl('printers')}
         WHERE id = $1 AND restaurant_id = $2
         FOR UPDATE`,
        [printerId, branch.id]
      );
      if (existing.rowCount === 0) throw new RequestError('Printer was not found.', 404);

      const current = existing.rows[0];
      const updated = await client.query(
        `UPDATE ${tbl('printers')}
         SET name = $1, ip_address = $2, port = $3, is_active = $4, updated_at = now()
         WHERE id = $5 AND restaurant_id = $6
         RETURNING id, name, ip_address, port, is_active, created_at, updated_at`,
        [
          patch.name ?? current.name,
          patch.ipAddress ?? current.ip_address,
          patch.port ?? current.port,
          patch.isActive ?? current.is_active,
          current.id,
          branch.id,
        ]
      );

      if (hasOwn(patch, 'responsibilities')) {
        await client.query(`DELETE FROM ${tbl('printer_responsibilities')} WHERE printer_id = $1`, [current.id]);
        for (const responsibility of patch.responsibilities) {
          await client.query(
            `INSERT INTO ${tbl('printer_responsibilities')} (printer_id, responsibility) VALUES ($1, $2)`,
            [current.id, responsibility]
          );
        }
      }

      const responsibilitiesResult = await client.query(
        `SELECT responsibility FROM ${tbl('printer_responsibilities')} WHERE printer_id = $1 ORDER BY responsibility`,
        [current.id]
      );
      await client.query('COMMIT');
      transactionStarted = false;
      return {
        success: true,
        printer: {
          ...updated.rows[0],
          responsibilities: responsibilitiesResult.rows.map((row) => row.responsibility),
        },
      };
    } catch (error) {
      if (transactionStarted) await client.query('ROLLBACK');
      return printerErrorResponse(error, reply, 'Failed to update printer.');
    } finally {
      client?.release();
    }
  });

  app.delete('/api/printers/:printerId', async (request, reply) => {
    try {
      const branch = await resolveRestaurant(request);
      const result = await db.query(
        `DELETE FROM ${tbl('printers')} WHERE id = $1 AND restaurant_id = $2 RETURNING id`,
        [request.params.printerId, branch.id]
      );
      if (result.rowCount === 0) throw new RequestError('Printer was not found.', 404);
      return { success: true, printer: result.rows[0] };
    } catch (error) {
      return printerErrorResponse(error, reply, 'Failed to delete printer.');
    }
  });

  app.get('/health', async (_request, reply) => {
    try {
      const result = await db.query('SELECT NOW() AS server_time');
      return {
        success: true,
        message: 'AHO REST Server is running',
        schema: dbSchema,
        database: 'connected',
        databaseTime: result.rows[0].server_time,
      };
    } catch (error) {
      app.log.error(error);
      reply.code(500);
      return {
        success: false,
        schema: dbSchema,
        message: 'Server is running but database connection failed',
        database: 'disconnected',
      };
    }
  });

  app.get('/api/tables', async (request, reply) => {
    try {
      const branch = await resolveRestaurant(request);
      const result = await db.query(
        `SELECT id, restaurant_id, table_number, table_name, seats, status, is_active, created_at
         FROM ${tbl('restaurant_tables')}
         WHERE restaurant_id = $1 AND is_active = true
         ORDER BY table_number`,
        [branch.id]
      );
      return { success: true, tables: result.rows };
    } catch (error) {
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to load tables',
      };
    }
  });

  app.post('/api/manage-tables', async (request, reply) => {
    let client;
    let transactionStarted = false;

    try {
      const branch = await resolveRestaurant(request);
      client = await db.connect();
      await client.query('BEGIN');
      transactionStarted = true;

      const restaurantResult = await client.query(
        `SELECT id FROM ${tbl('restaurants')} WHERE id = $1 FOR UPDATE`,
        [branch.id]
      );
      if (restaurantResult.rows.length === 0) {
        throw new RequestError('Restaurant branch was not found.', 404);
      }

      const tablesResult = await client.query(
        `SELECT id, table_number, is_active
         FROM ${tbl('restaurant_tables')}
         WHERE restaurant_id = $1
         ORDER BY table_number, created_at, id
         FOR UPDATE`,
        [branch.id]
      );

      const activeNumbers = new Set(
        tablesResult.rows
          .filter((table) => table.is_active === true)
          .map((table) => Number(table.table_number))
      );
      let tableNumber = 1;
      while (activeNumbers.has(tableNumber)) {
        tableNumber += 1;
      }

      const inactiveTable = tablesResult.rows.find(
        (table) => Number(table.table_number) === tableNumber && table.is_active !== true
      );
      let tableResult;

      if (inactiveTable) {
        tableResult = await client.query(
          `UPDATE ${tbl('restaurant_tables')}
           SET table_name = $1, seats = 4, status = 'empty', is_active = true
           WHERE id = $2 AND restaurant_id = $3
           RETURNING id, restaurant_id, table_number, table_name, seats, status, is_active, created_at`,
          [`Table ${tableNumber}`, inactiveTable.id, branch.id]
        );
      } else {
        tableResult = await client.query(
          `INSERT INTO ${tbl('restaurant_tables')} (
             restaurant_id, table_number, table_name, seats, status, is_active
           )
           VALUES ($1, $2, $3, 4, 'empty', true)
           RETURNING id, restaurant_id, table_number, table_name, seats, status, is_active, created_at`,
          [branch.id, tableNumber, `Table ${tableNumber}`]
        );
      }

      await client.query('COMMIT');
      transactionStarted = false;
      broadcastTablesChanged(branch.id, tableNumber);
      return { success: true, table: tableResult.rows[0] };
    } catch (error) {
      if (transactionStarted) await client.query('ROLLBACK');
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to add local table.',
      };
    } finally {
      client?.release();
    }
  });

  app.delete('/api/manage-tables/:tableNumber', async (request, reply) => {
    const tableNumber = Number(request.params.tableNumber);
    let client;
    let transactionStarted = false;

    try {
      const branch = await resolveRestaurant(request);
      if (!Number.isInteger(tableNumber) || tableNumber <= 0) {
        throw new RequestError('tableNumber must be a positive integer.');
      }

      client = await db.connect();
      await client.query('BEGIN');
      transactionStarted = true;

      const tableResult = await client.query(
        `SELECT id, status
         FROM ${tbl('restaurant_tables')}
         WHERE restaurant_id = $1 AND table_number = $2 AND is_active = true
         ORDER BY created_at, id
         LIMIT 1
         FOR UPDATE`,
        [branch.id, tableNumber]
      );
      if (tableResult.rows.length === 0) {
        throw new RequestError('Active table was not found for this branch.', 404);
      }
      if (tableResult.rows[0].status !== 'empty') {
        throw new RequestError('Only empty tables can be deactivated.', 409);
      }

      const updatedTableResult = await client.query(
        `UPDATE ${tbl('restaurant_tables')}
         SET is_active = false
         WHERE id = $1 AND restaurant_id = $2
         RETURNING id, restaurant_id, table_number, table_name, seats, status, is_active, created_at`,
        [tableResult.rows[0].id, branch.id]
      );

      await client.query('COMMIT');
      transactionStarted = false;
      broadcastTablesChanged(branch.id, tableNumber);
      return { success: true, table: updatedTableResult.rows[0] };
    } catch (error) {
      if (transactionStarted) await client.query('ROLLBACK');
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to deactivate local table.',
      };
    } finally {
      client?.release();
    }
  });

  app.patch('/api/tables/:tableNumber/status', async (request, reply) => {
    const tableNumber = Number(request.params.tableNumber);
    const { status } = request.body ?? {};

    try {
      const branch = await resolveRestaurant(request);
      if (!Number.isInteger(tableNumber) || tableNumber <= 0) {
        throw new RequestError('tableNumber must be a positive integer.');
      }
      if (!['reserved', 'occupied', 'empty'].includes(status)) {
        throw new RequestError('status must be reserved, occupied, or empty.');
      }

      const result = await db.query(
        `UPDATE ${tbl('restaurant_tables')}
         SET status = $1
         WHERE restaurant_id = $2 AND table_number = $3
         RETURNING id, restaurant_id, table_number, table_name, status, is_active, created_at`,
        [status, branch.id, tableNumber]
      );
      if (result.rows.length === 0) {
        throw new RequestError('Table was not found for this branch.', 404);
      }

      broadcastTablesChanged(branch.id, tableNumber);
      return { success: true, table: result.rows[0] };
    } catch (error) {
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to update local table status.',
      };
    }
  });

  app.get('/api/tables/overview', async (request, reply) => {
    try {
      const branch = await resolveRestaurant(request);
      const result = await db.query(
        `WITH active_tables AS (
           SELECT id, table_number, status
           FROM ${tbl('restaurant_tables')}
           WHERE restaurant_id = $1 AND is_active = true
         ),
         latest_open_orders AS (
           SELECT id, table_id, subtotal, discount, total,
                  ROW_NUMBER() OVER (PARTITION BY table_id ORDER BY created_at DESC, id DESC) AS order_rank
           FROM ${tbl('orders')}
           WHERE restaurant_id = $1 AND status = 'Open'
         )
         SELECT t.id AS table_id, t.table_number, t.status AS table_status,
                o.id AS order_id, o.subtotal, o.discount, o.total,
                oi.menu_item_id, oi.price_type, oi.quantity, oi.unit_price, mi.name AS item_name
         FROM active_tables t
         LEFT JOIN latest_open_orders o ON o.table_id = t.id AND o.order_rank = 1
         LEFT JOIN ${tbl('order_items')} oi ON oi.order_id = o.id
         LEFT JOIN ${tbl('menu_items')} mi ON mi.id = oi.menu_item_id
         ORDER BY t.table_number, oi.created_at, oi.id`,
        [branch.id]
      );

      const tablesById = new Map();
      for (const row of result.rows) {
        let table = tablesById.get(row.table_id);
        if (!table) {
          table = {
            id: row.table_id,
            table_number: row.table_number,
            status: row.table_status,
            order:
              row.order_id === null
                ? null
                : {
                    id: row.order_id,
                    subtotal: row.subtotal,
                    discount: row.discount,
                    total: row.total,
                    items: [],
                  },
          };
          tablesById.set(row.table_id, table);
        }
        if (table.order && row.menu_item_id !== null) {
          table.order.items.push({
            menu_item_id: row.menu_item_id,
            price_type: row.price_type,
            name: row.item_name ?? '',
            quantity: row.quantity,
            unit_price: row.unit_price,
          });
        }
      }

      return { success: true, tables: [...tablesById.values()] };
    } catch (error) {
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to load tables overview.',
      };
    }
  });

  app.get('/api/tables/:tableNumber/open-order', async (request, reply) => {
    const tableNumber = Number(request.params.tableNumber);

    try {
      const branch = await resolveRestaurant(request);
      if (!Number.isInteger(tableNumber) || tableNumber <= 0) {
        throw new RequestError('tableNumber must be a positive integer.');
      }

      const result = await db.query(
        `WITH matching_table AS (
           SELECT id FROM ${tbl('restaurant_tables')}
           WHERE restaurant_id = $1 AND table_number = $2
           LIMIT 1
         ),
         latest_open_order AS (
           SELECT id, table_id, order_number, subtotal, discount, total, created_at
           FROM ${tbl('orders')}
           WHERE restaurant_id = $1 AND table_id = (SELECT id FROM matching_table) AND status = 'Open'
           ORDER BY created_at DESC, id DESC
           LIMIT 1
         )
         SELECT o.id AS order_id, o.table_id, o.order_number, o.subtotal, o.discount, o.total, o.created_at,
                oi.id AS item_id, oi.menu_item_id, oi.price_type, oi.quantity, oi.printed_quantity,
                oi.unit_price, mi.name AS item_name, mc.name AS category_name
         FROM latest_open_order o
         LEFT JOIN ${tbl('order_items')} oi ON oi.order_id = o.id
         LEFT JOIN ${tbl('menu_items')} mi ON mi.id = oi.menu_item_id
         LEFT JOIN ${tbl('menu_categories')} mc ON mc.id = mi.category_id
         ORDER BY oi.created_at, oi.id`,
        [branch.id, tableNumber]
      );

      if (result.rows.length === 0) {
        reply.code(404);
        return { success: false, message: 'No open order was found for this table.' };
      }

      const firstRow = result.rows[0];
      const order = {
        id: firstRow.order_id,
        table_id: firstRow.table_id,
        order_number: firstRow.order_number,
        subtotal: firstRow.subtotal,
        discount: firstRow.discount,
        total: firstRow.total,
        created_at: firstRow.created_at,
        items: [],
      };
      for (const row of result.rows) {
        if (row.item_id === null) continue;
        order.items.push({
          id: row.item_id,
          menu_item_id: row.menu_item_id,
          price_type: row.price_type,
          quantity: row.quantity,
          printed_quantity: row.printed_quantity,
          unit_price: row.unit_price,
          item_name: row.item_name ?? '',
          category_name: row.category_name ?? '',
        });
      }
      return { success: true, order };
    } catch (error) {
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to load the local open order.',
      };
    }
  });

  app.post('/api/tables/:tableNumber/open-order/save-changes', async (request, reply) => {
    const tableNumber = Number(request.params.tableNumber);
    const { items, discount } = request.body ?? {};
    let client;
    let transactionStarted = false;

    try {
      const branch = await resolveRestaurant(request);
      if (!Number.isInteger(tableNumber) || tableNumber <= 0) {
        throw new RequestError('tableNumber must be a positive integer.');
      }

      const requestedItems = changedOrderItems(items);
      const requestedDiscount = readNumber(discount, 'discount');
      if (requestedDiscount < 0) {
        throw new RequestError('discount must be non-negative.');
      }

      client = await db.connect();
      await client.query('BEGIN');
      transactionStarted = true;

      const tableResult = await client.query(
        `SELECT id FROM ${tbl('restaurant_tables')}
         WHERE restaurant_id = $1 AND table_number = $2
         LIMIT 1 FOR UPDATE`,
        [branch.id, tableNumber]
      );
      if (tableResult.rows.length === 0) {
        throw new RequestError('Table was not found for this branch.', 404);
      }

      const orderResult = await client.query(
        `SELECT id FROM ${tbl('orders')}
         WHERE restaurant_id = $1 AND table_id = $2 AND status = 'Open'
         ORDER BY created_at DESC, id DESC
         LIMIT 1 FOR UPDATE`,
        [branch.id, tableResult.rows[0].id]
      );
      if (orderResult.rows.length === 0) {
        throw new RequestError('No open order was found for this table.', 404);
      }

      const orderId = orderResult.rows[0].id;
      const existingResult = await client.query(
        `SELECT id, menu_item_id, price_type FROM ${tbl('order_items')} WHERE order_id = $1 FOR UPDATE`,
        [orderId]
      );
      const existingItems = existingResult.rows;
      const requestedKeys = new Set(requestedItems.map((item) => item.key));

      for (const item of requestedItems) {
        const existingItem = existingItems.find(
          (row) => row.menu_item_id === item.menuItemId && row.price_type === item.priceType
        );
        const totalPrice = item.unitPrice * item.quantity;

        if (existingItem) {
          await client.query(
            `UPDATE ${tbl('order_items')} SET quantity = $1, unit_price = $2, total_price = $3 WHERE id = $4`,
            [item.quantity, item.unitPrice, totalPrice, existingItem.id]
          );
        } else {
          await client.query(
            `INSERT INTO ${tbl('order_items')} (order_id, menu_item_id, price_type, quantity, unit_price, total_price)
             VALUES ($1, $2, $3, $4, $5, $6)`,
            [orderId, item.menuItemId, item.priceType, item.quantity, item.unitPrice, totalPrice]
          );
        }
      }

      for (const existingItem of existingItems) {
        const key = `${existingItem.menu_item_id}:${existingItem.price_type}`;
        if (!requestedKeys.has(key)) {
          await client.query(`DELETE FROM ${tbl('order_items')} WHERE id = $1`, [existingItem.id]);
        }
      }

      const totalsResult = await client.query(
        `SELECT COALESCE(SUM(total_price), 0) AS subtotal FROM ${tbl('order_items')} WHERE order_id = $1`,
        [orderId]
      );
      const subtotal = totalsResult.rows[0].subtotal;

      const updatedOrderResult = await client.query(
        `UPDATE ${tbl('orders')}
         SET subtotal = $1, discount = $2, total = $1::numeric - $2::numeric
         WHERE id = $3 AND restaurant_id = $4
         RETURNING id, table_id, order_number, subtotal, discount, total, created_at`,
        [subtotal, requestedDiscount, orderId, branch.id]
      );

      await client.query('COMMIT');
      transactionStarted = false;
      broadcastTablesChanged(branch.id, tableNumber);
      return { success: true, order: updatedOrderResult.rows[0] };
    } catch (error) {
      if (transactionStarted) await client.query('ROLLBACK');
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to save local order changes.',
      };
    } finally {
      client?.release();
    }
  });

  app.post('/api/tables/:tableNumber/open-order/complete', async (request, reply) => {
    const tableNumber = Number(request.params.tableNumber);
    const { subtotal, discount, total } = request.body ?? {};
    let client;
    let transactionStarted = false;

    try {
      const branch = await resolveRestaurant(request);
      if (!Number.isInteger(tableNumber) || tableNumber <= 0) {
        throw new RequestError('tableNumber must be a positive integer.');
      }

      const submittedSubtotal = readNumber(subtotal, 'subtotal');
      const submittedDiscount = readNumber(discount, 'discount');
      const submittedTotal = readNumber(total, 'total');

      client = await db.connect();
      await client.query('BEGIN');
      transactionStarted = true;

      const tableResult = await client.query(
        `SELECT id FROM ${tbl('restaurant_tables')}
         WHERE restaurant_id = $1 AND table_number = $2
         LIMIT 1 FOR UPDATE`,
        [branch.id, tableNumber]
      );
      if (tableResult.rows.length === 0) {
        throw new RequestError('Table was not found for this branch.', 404);
      }

      const tableId = tableResult.rows[0].id;
      const openOrderResult = await client.query(
        `SELECT id FROM ${tbl('orders')}
         WHERE restaurant_id = $1 AND table_id = $2 AND status = 'Open'
         ORDER BY created_at DESC, id DESC
         LIMIT 1 FOR UPDATE`,
        [branch.id, tableId]
      );

      let order = null;
      if (openOrderResult.rows.length > 0) {
        const orderResult = await client.query(
          `UPDATE ${tbl('orders')}
           SET status = 'Completed', subtotal = $1, discount = $2, total = $3,
               payment_status = 'Paid', closed_at = COALESCE(closed_at, NOW())
           WHERE id = $4 AND restaurant_id = $5
           RETURNING id, table_id, order_number, status, subtotal, discount, tax,
                     total, payment_status, payment_method, closed_at`,
          [submittedSubtotal, submittedDiscount, submittedTotal, openOrderResult.rows[0].id, branch.id]
        );
        order = orderResult.rows[0];
      }

      const updatedTableResult = await client.query(
        `UPDATE ${tbl('restaurant_tables')}
         SET status = 'empty'
         WHERE id = $1 AND restaurant_id = $2
         RETURNING id, table_number, status`,
        [tableId, branch.id]
      );

      await client.query('COMMIT');
      transactionStarted = false;
      broadcastTablesChanged(branch.id, tableNumber);
      return { success: true, order, table: updatedTableResult.rows[0] };
    } catch (error) {
      if (transactionStarted) await client.query('ROLLBACK');
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to complete local order.',
      };
    } finally {
      client?.release();
    }
  });

  app.post('/api/tables/:tableNumber/open-order/cancel', async (request, reply) => {
    const tableNumber = Number(request.params.tableNumber);
    let client;
    let transactionStarted = false;

    try {
      const branch = await resolveRestaurant(request);
      if (!Number.isInteger(tableNumber) || tableNumber <= 0) {
        throw new RequestError('tableNumber must be a positive integer.');
      }

      client = await db.connect();
      await client.query('BEGIN');
      transactionStarted = true;

      const tableResult = await client.query(
        `SELECT id FROM ${tbl('restaurant_tables')}
         WHERE restaurant_id = $1 AND table_number = $2
         LIMIT 1 FOR UPDATE`,
        [branch.id, tableNumber]
      );
      if (tableResult.rows.length === 0) {
        throw new RequestError('Table was not found for this branch.', 404);
      }

      const tableId = tableResult.rows[0].id;
      const openOrderResult = await client.query(
        `SELECT id FROM ${tbl('orders')}
         WHERE restaurant_id = $1 AND table_id = $2 AND status = 'Open'
         ORDER BY created_at DESC, id DESC
         LIMIT 1 FOR UPDATE`,
        [branch.id, tableId]
      );

      let order = null;
      if (openOrderResult.rows.length > 0) {
        const orderResult = await client.query(
          `UPDATE ${tbl('orders')}
           SET status = 'Cancelled', payment_status = 'Unpaid'
           WHERE id = $1 AND restaurant_id = $2
           RETURNING id, table_id, order_number, status, subtotal, discount, tax,
                     total, payment_status, payment_method, closed_at`,
          [openOrderResult.rows[0].id, branch.id]
        );
        order = orderResult.rows[0];
      }

      const updatedTableResult = await client.query(
        `UPDATE ${tbl('restaurant_tables')}
         SET status = 'empty'
         WHERE id = $1 AND restaurant_id = $2
         RETURNING id, table_number, status`,
        [tableId, branch.id]
      );

      await client.query('COMMIT');
      transactionStarted = false;
      broadcastTablesChanged(branch.id, tableNumber);
      return { success: true, order, table: updatedTableResult.rows[0] };
    } catch (error) {
      if (transactionStarted) await client.query('ROLLBACK');
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to cancel local order.',
      };
    } finally {
      client?.release();
    }
  });

  app.get('/api/tables/:tableNumber/open-order/print-data', async (request, reply) => {
    const tableNumber = Number(request.params.tableNumber);

    try {
      const branch = await resolveRestaurant(request);
      if (!Number.isInteger(tableNumber) || tableNumber <= 0) {
        throw new RequestError('tableNumber must be a positive integer.');
      }

      const result = await db.query(
        `WITH matching_table AS (
           SELECT id, table_number FROM ${tbl('restaurant_tables')}
           WHERE restaurant_id = $1 AND table_number = $2
           LIMIT 1
         ),
         latest_open_order AS (
           SELECT id, table_id, order_number, subtotal, discount, total
           FROM ${tbl('orders')}
           WHERE restaurant_id = $1 AND table_id = (SELECT id FROM matching_table) AND status = 'Open'
           ORDER BY created_at DESC, id DESC
           LIMIT 1
         )
         SELECT o.id AS order_id, o.order_number, o.subtotal, o.discount, o.total, t.table_number,
                oi.id AS order_item_id, oi.menu_item_id, oi.price_type,
                mi.name AS name, mc.name AS category,
                oi.quantity, oi.unit_price, oi.printed_quantity, oi.sent_to_kitchen
         FROM latest_open_order o
         JOIN matching_table t ON t.id = o.table_id
         LEFT JOIN ${tbl('order_items')} oi ON oi.order_id = o.id
         LEFT JOIN ${tbl('menu_items')} mi ON mi.id = oi.menu_item_id
         LEFT JOIN ${tbl('menu_categories')} mc ON mc.id = mi.category_id
         ORDER BY oi.created_at, oi.id`,
        [branch.id, tableNumber]
      );

      if (result.rows.length === 0) {
        reply.code(404);
        return { success: false, message: 'No open order was found for this table.' };
      }

      const firstRow = result.rows[0];
      const order = {
        id: firstRow.order_id,
        order_number: firstRow.order_number,
        table_number: firstRow.table_number,
        subtotal: firstRow.subtotal,
        discount: firstRow.discount,
        total: firstRow.total,
        items: [],
      };
      for (const row of result.rows) {
        if (row.order_item_id === null) continue;
        order.items.push({
          order_item_id: row.order_item_id,
          menu_item_id: row.menu_item_id,
          price_type: row.price_type,
          name: row.name ?? '',
          category: row.category ?? '',
          quantity: row.quantity,
          unit_price: row.unit_price,
          printed_quantity: row.printed_quantity,
          sent_to_kitchen: row.sent_to_kitchen,
        });
      }
      return { success: true, order };
    } catch (error) {
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to load local print data.',
      };
    }
  });

  app.post('/api/orders/:orderId/mark-printed', async (request, reply) => {
    const { orderId } = request.params;
    const { items } = request.body ?? {};
    let client;
    let transactionStarted = false;

    try {
      const branch = await resolveRestaurant(request);
      const updates = printedItemUpdates(items);
      client = await db.connect();
      await client.query('BEGIN');
      transactionStarted = true;

      const orderResult = await client.query(
        `SELECT id FROM ${tbl('orders')}
         WHERE id = $1 AND restaurant_id = $2 AND status = 'Open'
         FOR UPDATE`,
        [orderId, branch.id]
      );
      if (orderResult.rows.length === 0) {
        throw new RequestError('Open order was not found for this branch.', 404);
      }

      const itemIds = updates.map((item) => item.orderItemId);
      const itemResult = await client.query(
        `SELECT id, quantity FROM ${tbl('order_items')}
         WHERE order_id = $1 AND id = ANY($2::uuid[])
         FOR UPDATE`,
        [orderId, itemIds]
      );
      if (itemResult.rows.length !== updates.length) {
        throw new RequestError('Every acknowledged item must belong to the target order.');
      }

      const itemsById = new Map(itemResult.rows.map((item) => [item.id, item]));
      for (const update of updates) {
        const orderItem = itemsById.get(update.orderItemId);
        if (update.printedQuantity > Number(orderItem.quantity)) {
          throw new RequestError('printedQuantity cannot exceed the current item quantity.');
        }
      }

      for (const update of updates) {
        await client.query(
          `UPDATE ${tbl('order_items')} SET printed_quantity = $1 WHERE id = $2`,
          [update.printedQuantity, update.orderItemId]
        );
      }

      await client.query('COMMIT');
      transactionStarted = false;
      return { success: true };
    } catch (error) {
      if (transactionStarted) await client.query('ROLLBACK');
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to record local print state.',
      };
    } finally {
      client?.release();
    }
  });

  app.get('/api/menu', async (request, reply) => {
    try {
      const branch = await resolveRestaurant(request);
      const [categoriesResult, menuItemsResult] = await Promise.all([
        db.query(
          `SELECT id, restaurant_id, name, icon, sort_order, is_active
           FROM ${tbl('menu_categories')}
           WHERE restaurant_id = $1 AND is_active = true
           ORDER BY sort_order, name, id`,
          [branch.id]
        ),
        db.query(
          `SELECT id, restaurant_id, category_id, name, description, price, image_url,
                  is_available, sort_order, price_normal, price_special, price_vip
           FROM ${tbl('menu_items')}
           WHERE restaurant_id = $1 AND is_available = true
           ORDER BY name, id`,
          [branch.id]
        ),
      ]);
      return {
        success: true,
        categories: categoriesResult.rows,
        menuItems: menuItemsResult.rows,
      };
    } catch (error) {
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to load menu',
      };
    }
  });

  app.get('/api/admin/menu', async (request, reply) => {
    try {
      const branch = await resolveRestaurant(request);
      const [categoriesResult, menuItemsResult] = await Promise.all([
        db.query(
          `SELECT id, restaurant_id, name, icon, sort_order, is_active, created_at
           FROM ${tbl('menu_categories')}
           WHERE restaurant_id = $1
           ORDER BY sort_order, name, id`,
          [branch.id]
        ),
        db.query(
          `SELECT id, restaurant_id, category_id, name, description, price, image_url,
                  is_available, sort_order, created_at, updated_at,
                  price_normal, price_special, price_vip
           FROM ${tbl('menu_items')}
           WHERE restaurant_id = $1 AND is_available = true
           ORDER BY name, id`,
          [branch.id]
        ),
      ]);
      return {
        success: true,
        categories: categoriesResult.rows,
        menuItems: menuItemsResult.rows,
      };
    } catch (error) {
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to load the admin menu.',
      };
    }
  });

  app.post('/api/admin/menu/categories', async (request, reply) => {
    try {
      const branch = await resolveRestaurant(request);
      const name = readName(request.body?.name);
      const result = await db.query(
        `INSERT INTO ${tbl('menu_categories')} (restaurant_id, name, sort_order)
         VALUES ($1, $2, 0)
         RETURNING id, restaurant_id, name, icon, sort_order, is_active, created_at`,
        [branch.id, name]
      );
      reply.code(201);
      return { success: true, category: result.rows[0] };
    } catch (error) {
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to add menu category.',
      };
    }
  });

  app.post('/api/admin/menu/images', async (request, reply) => {
    try {
      await resolveRestaurant(request);
      const file = await request.file();
      if (!file) throw new RequestError('An image file is required.');

      const bytes = await file.toBuffer();
      const imageType = readImageType(bytes);
      const fileName = `${randomUUID()}.${imageType.extension}`;
      await writeFile(path.join(menuUploadDirectory, fileName), bytes, { flag: 'wx' });

      reply.code(201);
      return {
        success: true,
        imageUrl: `/uploads/menu/${fileName}`,
        contentType: imageType.contentType,
      };
    } catch (error) {
      app.log.error(error);
      const isTooLarge = error?.code === 'FST_REQ_FILE_TOO_LARGE';
      reply.code(isTooLarge ? 400 : error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: isTooLarge
          ? `Menu images must be ${maxMenuImageBytes / (1024 * 1024)} MB or smaller.`
          : error instanceof RequestError
            ? error.message
            : 'Failed to upload menu image.',
      };
    }
  });

  const ensureMenuCategory = async (categoryId, restaurantId) => {
    if (typeof categoryId !== 'string' || categoryId.length === 0) {
      throw new RequestError('category_id is required.');
    }
    const result = await db.query(
      `SELECT id FROM ${tbl('menu_categories')} WHERE id = $1 AND restaurant_id = $2`,
      [categoryId, restaurantId]
    );
    if (result.rowCount === 0) {
      throw new RequestError('The selected category was not found for this restaurant.', 404);
    }
  };

  app.post('/api/admin/menu/items', async (request, reply) => {
    try {
      const branch = await resolveRestaurant(request);
      const body = request.body ?? {};
      const name = readName(body.name);
      const categoryId = body.category_id;
      const priceNormal = readNumber(body.price_normal, 'price_normal');
      const priceSpecial = readNumber(body.price_special, 'price_special');
      const priceVip = readNumber(body.price_vip, 'price_vip');

      if (body.image_url !== null && body.image_url !== undefined && typeof body.image_url !== 'string') {
        throw new RequestError('image_url must be a string or null.');
      }

      await ensureMenuCategory(categoryId, branch.id);
      const result = await db.query(
        `INSERT INTO ${tbl('menu_items')} (
           restaurant_id, category_id, name, price, image_url, is_available,
           price_normal, price_special, price_vip
         )
         VALUES ($1, $2, $3, $4, $5, true, $4, $6, $7)
         RETURNING id, restaurant_id, category_id, name, description, price, image_url,
                   is_available, sort_order, created_at, updated_at,
                   price_normal, price_special, price_vip`,
        [branch.id, categoryId, name, priceNormal, body.image_url ?? null, priceSpecial, priceVip]
      );
      reply.code(201);
      return { success: true, item: result.rows[0] };
    } catch (error) {
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to add menu item.',
      };
    }
  });

  app.patch('/api/admin/menu/items/:itemId', async (request, reply) => {
    try {
      const branch = await resolveRestaurant(request);
      const body = request.body ?? {};
      const fields = [];
      const values = [];

      const addField = (column, value) => {
        values.push(value);
        fields.push(`${column} = $${values.length}`);
      };

      if (Object.hasOwn(body, 'category_id')) {
        await ensureMenuCategory(body.category_id, branch.id);
        addField('category_id', body.category_id);
      }
      if (Object.hasOwn(body, 'name')) addField('name', readName(body.name));
      if (Object.hasOwn(body, 'price')) addField('price', readNumber(body.price, 'price'));
      if (Object.hasOwn(body, 'price_normal')) addField('price_normal', readNumber(body.price_normal, 'price_normal'));
      if (Object.hasOwn(body, 'price_special')) addField('price_special', readNumber(body.price_special, 'price_special'));
      if (Object.hasOwn(body, 'price_vip')) addField('price_vip', readNumber(body.price_vip, 'price_vip'));
      if (Object.hasOwn(body, 'image_url')) {
        if (body.image_url !== null && typeof body.image_url !== 'string') {
          throw new RequestError('image_url must be a string or null.');
        }
        addField('image_url', body.image_url);
      }

      if (fields.length === 0) {
        throw new RequestError('No editable menu item fields were supplied.');
      }

      values.push(request.params.itemId, branch.id);
      const result = await db.query(
        `UPDATE ${tbl('menu_items')}
         SET ${fields.join(', ')}
         WHERE id = $${values.length - 1} AND restaurant_id = $${values.length}
         RETURNING id, restaurant_id, category_id, name, description, price, image_url,
                   is_available, sort_order, created_at, updated_at,
                   price_normal, price_special, price_vip`,
        values
      );
      if (result.rowCount === 0) throw new RequestError('Menu item was not found.', 404);
      return { success: true, item: result.rows[0] };
    } catch (error) {
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to update menu item.',
      };
    }
  });

  app.delete('/api/admin/menu/items/:itemId', async (request, reply) => {
    try {
      const branch = await resolveRestaurant(request);
      const result = await db.query(
        `UPDATE ${tbl('menu_items')} SET is_available = false WHERE id = $1 AND restaurant_id = $2 RETURNING id, is_available`,
        [request.params.itemId, branch.id]
      );
      if (result.rowCount === 0) throw new RequestError('Menu item was not found.', 404);
      return { success: true, item: result.rows[0] };
    } catch (error) {
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to disable menu item.',
      };
    }
  });

  const ensureExpenseCategory = async (categoryId, restaurantId) => {
    if (typeof categoryId !== 'string' || categoryId.length === 0) {
      throw new RequestError('category_id is required.');
    }
    const result = await db.query(
      `SELECT id FROM ${tbl('expense_categories')} WHERE id = $1 AND restaurant_id = $2`,
      [categoryId, restaurantId]
    );
    if (result.rowCount === 0) {
      throw new RequestError('The selected expense category was not found for this restaurant.', 404);
    }
  };

  app.get('/api/expenses', async (request, reply) => {
    try {
      const branch = await resolveRestaurant(request);
      const [categoriesResult, expensesResult] = await Promise.all([
        db.query(`SELECT id, name FROM ${tbl('expense_categories')} WHERE restaurant_id = $1`, [branch.id]),
        db.query(
          `SELECT id, category_id, description, amount, expense_date FROM ${tbl('expenses')} WHERE restaurant_id = $1`,
          [branch.id]
        ),
      ]);
      return { success: true, categories: categoriesResult.rows, expenses: expensesResult.rows };
    } catch (error) {
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to load expenses.',
      };
    }
  });

  app.post('/api/expense-categories', async (request, reply) => {
    try {
      const branch = await resolveRestaurant(request);
      const name = readName(request.body?.name);
      const result = await db.query(
        `INSERT INTO ${tbl('expense_categories')} (restaurant_id, name) VALUES ($1, $2) RETURNING id, name`,
        [branch.id, name]
      );
      reply.code(201);
      return { success: true, category: result.rows[0] };
    } catch (error) {
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to add expense category.',
      };
    }
  });

  app.post('/api/expenses', async (request, reply) => {
    try {
      const branch = await resolveRestaurant(request);
      const body = request.body ?? {};
      await ensureExpenseCategory(body.category_id, branch.id);
      const amount = readNumber(body.amount, 'amount');

      if (body.description !== undefined && typeof body.description !== 'string') {
        throw new RequestError('description must be a string.');
      }
      if (typeof body.expense_date !== 'string' || body.expense_date.trim().length === 0) {
        throw new RequestError('expense_date is required.');
      }

      const result = await db.query(
        `INSERT INTO ${tbl('expenses')} (restaurant_id, category_id, description, amount, expense_date)
         VALUES ($1, $2, $3, $4, $5)
         RETURNING id, category_id, description, amount, expense_date`,
        [branch.id, body.category_id, body.description ?? '', amount, body.expense_date]
      );
      reply.code(201);
      return { success: true, expense: result.rows[0] };
    } catch (error) {
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to add expense.',
      };
    }
  });

  app.delete('/api/expenses/:expenseId', async (request, reply) => {
    try {
      const branch = await resolveRestaurant(request);
      const result = await db.query(
        `DELETE FROM ${tbl('expenses')} WHERE id = $1 AND restaurant_id = $2 RETURNING id`,
        [request.params.expenseId, branch.id]
      );
      if (result.rowCount === 0) throw new RequestError('Expense was not found.', 404);
      return { success: true, expense: result.rows[0] };
    } catch (error) {
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to delete expense.',
      };
    }
  });

  app.get('/api/purchases', async (request, reply) => {
    try {
      const branch = await resolveRestaurant(request);
      const result = await db.query(
        `SELECT ${purchaseColumns} FROM ${tbl('purchases')} WHERE restaurant_id = $1 ORDER BY purchase_date DESC`,
        [branch.id]
      );
      return { success: true, purchases: result.rows };
    } catch (error) {
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to load purchases.',
      };
    }
  });

  app.post('/api/purchases', async (request, reply) => {
    try {
      const branch = await resolveRestaurant(request);
      const purchase = readPurchase(request.body);
      const result = await db.query(
        `INSERT INTO ${tbl('purchases')} (restaurant_id, supplier_id, supplier_name, item_name, category, quantity, unit,
            unit_price, total_price, paid, purchase_date, notes)
         VALUES ($1, NULL, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11)
         RETURNING ${purchaseColumns}`,
        [
          branch.id,
          purchase.supplierName,
          purchase.itemName,
          purchase.category,
          purchase.quantity,
          purchase.unit,
          purchase.unitPrice,
          purchase.totalPrice,
          purchase.paid,
          purchase.purchaseDate,
          purchase.notes,
        ]
      );
      reply.code(201);
      return { success: true, purchase: result.rows[0] };
    } catch (error) {
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to add purchase.',
      };
    }
  });

  app.patch('/api/purchases/:purchaseId', async (request, reply) => {
    try {
      const branch = await resolveRestaurant(request);
      const purchase = readPurchase(request.body);
      const result = await db.query(
        `UPDATE ${tbl('purchases')}
         SET supplier_id = NULL, supplier_name = $1, item_name = $2, category = $3, quantity = $4,
             unit = $5, unit_price = $6, total_price = $7, paid = $8, purchase_date = $9, notes = $10
         WHERE id = $11 AND restaurant_id = $12
         RETURNING ${purchaseColumns}`,
        [
          purchase.supplierName,
          purchase.itemName,
          purchase.category,
          purchase.quantity,
          purchase.unit,
          purchase.unitPrice,
          purchase.totalPrice,
          purchase.paid,
          purchase.purchaseDate,
          purchase.notes,
          request.params.purchaseId,
          branch.id,
        ]
      );
      if (result.rowCount === 0) throw new RequestError('Purchase was not found.', 404);
      return { success: true, purchase: result.rows[0] };
    } catch (error) {
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to update purchase.',
      };
    }
  });

  app.delete('/api/purchases/:purchaseId', async (request, reply) => {
    try {
      const branch = await resolveRestaurant(request);
      const result = await db.query(
        `DELETE FROM ${tbl('purchases')} WHERE id = $1 AND restaurant_id = $2 RETURNING id`,
        [request.params.purchaseId, branch.id]
      );
      if (result.rowCount === 0) throw new RequestError('Purchase was not found.', 404);
      return { success: true, purchase: result.rows[0] };
    } catch (error) {
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to delete purchase.',
      };
    }
  });

  app.get('/api/accounts/summary', async (request, reply) => {
    try {
      const branch = await resolveRestaurant(request);
      const { start, end } = accountBusinessRange();
      const startIso = start.toISOString();
      const endIso = end.toISOString();

      const [salesResult, expensesResult, purchasesResult, unpaidResult, paymentsResult] =
        await Promise.all([
          db.query(
            `SELECT COALESCE(SUM(total), 0) AS total FROM ${tbl('orders')}
             WHERE restaurant_id = $1 AND status = 'Completed' AND created_at >= $2 AND created_at < $3`,
            [branch.id, startIso, endIso]
          ),
          db.query(
            `SELECT COALESCE(SUM(amount), 0) AS total FROM ${tbl('expenses')}
             WHERE restaurant_id = $1 AND expense_date >= $2 AND expense_date < $3`,
            [branch.id, startIso, endIso]
          ),
          db.query(
            `SELECT COALESCE(SUM(total_price), 0) AS total FROM ${tbl('purchases')}
             WHERE restaurant_id = $1 AND purchase_date >= $2 AND purchase_date < $3`,
            [branch.id, startIso, endIso]
          ),
          db.query(
            `SELECT COALESCE(SUM(total_price), 0) AS total FROM ${tbl('purchases')}
             WHERE restaurant_id = $1 AND paid = false`,
            [branch.id]
          ),
          db.query(
            `SELECT COALESCE(SUM(amount), 0) AS total FROM ${tbl('supplier_payments')}
             WHERE restaurant_id = $1`,
            [branch.id]
          ),
        ]);

      const sales = aggregateNumber(salesResult.rows[0]);
      const expenses = aggregateNumber(expensesResult.rows[0]);
      const purchases = aggregateNumber(purchasesResult.rows[0]);
      const supplierDebt =
        aggregateNumber(unpaidResult.rows[0]) - aggregateNumber(paymentsResult.rows[0]);

      return {
        success: true,
        sales,
        expenses,
        purchases,
        grossProfit: sales - purchases,
        netProfit: sales - purchases - expenses,
        cashBalance: sales - expenses,
        supplierDebt,
      };
    } catch (error) {
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to load account summary.',
      };
    }
  });

  app.get('/api/accounts/summary-range', async (request, reply) => {
    try {
      const branch = await resolveRestaurant(request);
      const { start, end } = reportRange(request.query);

      const [salesResult, expensesResult, purchasesResult, unpaidResult, paymentsResult] =
        await Promise.all([
          db.query(
            `SELECT COALESCE(SUM(total), 0) AS total FROM ${tbl('orders')}
             WHERE restaurant_id = $1 AND status = 'Completed' AND created_at >= $2 AND created_at < $3`,
            [branch.id, start, end]
          ),
          db.query(
            `SELECT COALESCE(SUM(amount), 0) AS total FROM ${tbl('expenses')}
             WHERE restaurant_id = $1 AND expense_date >= $2 AND expense_date < $3`,
            [branch.id, start, end]
          ),
          db.query(
            `SELECT COALESCE(SUM(total_price), 0) AS total FROM ${tbl('purchases')}
             WHERE restaurant_id = $1 AND purchase_date >= $2 AND purchase_date < $3`,
            [branch.id, start, end]
          ),
          db.query(
            `SELECT COALESCE(SUM(total_price), 0) AS total FROM ${tbl('purchases')}
             WHERE restaurant_id = $1 AND paid = false`,
            [branch.id]
          ),
          db.query(
            `SELECT COALESCE(SUM(amount), 0) AS total FROM ${tbl('supplier_payments')}
             WHERE restaurant_id = $1`,
            [branch.id]
          ),
        ]);

      const sales = aggregateNumber(salesResult.rows[0]);
      const expenses = aggregateNumber(expensesResult.rows[0]);
      const purchases = aggregateNumber(purchasesResult.rows[0]);
      const supplierDebt =
        aggregateNumber(unpaidResult.rows[0]) - aggregateNumber(paymentsResult.rows[0]);

      return {
        success: true,
        sales,
        expenses,
        purchases,
        grossProfit: sales - purchases,
        netProfit: sales - purchases - expenses,
        cashBalance: sales - expenses,
        supplierDebt,
      };
    } catch (error) {
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to load local account summary.',
      };
    }
  });

  app.get('/api/reports/business-data', async (request, reply) => {
    try {
      const branch = await resolveRestaurant(request);
      const { start, end } = reportRange(request.query);

      const [ordersResult, expensesResult, purchasesResult, tablesResult, categoriesResult] =
        await Promise.all([
          db.query(
            `SELECT id, table_id, total, payment_status, created_at
             FROM ${tbl('orders')}
             WHERE restaurant_id = $1 AND status = 'Completed' AND created_at >= $2 AND created_at < $3
             ORDER BY created_at`,
            [branch.id, start, end]
          ),
          db.query(
            `SELECT e.category_id, e.description, e.amount, e.expense_date, ec.name AS category_name
             FROM ${tbl('expenses')} e
             LEFT JOIN ${tbl('expense_categories')} ec ON ec.id = e.category_id
             WHERE e.restaurant_id = $1 AND e.expense_date >= $2 AND e.expense_date < $3
             ORDER BY e.expense_date`,
            [branch.id, start, end]
          ),
          db.query(
            `SELECT supplier_id, supplier_name, item_name, category, quantity, unit, unit_price,
                    total_price, paid, purchase_date
             FROM ${tbl('purchases')}
             WHERE restaurant_id = $1 AND purchase_date >= $2 AND purchase_date < $3
             ORDER BY purchase_date`,
            [branch.id, start, end]
          ),
          db.query(
            `SELECT id, table_number FROM ${tbl('restaurant_tables')} WHERE restaurant_id = $1`,
            [branch.id]
          ),
          db.query(
            `SELECT id, name FROM ${tbl('expense_categories')} WHERE restaurant_id = $1`,
            [branch.id]
          ),
        ]);

      const orders = ordersResult.rows;
      const orderIds = orders.map((order) => order.id);
      const orderItemsResult =
        orderIds.length === 0
          ? { rows: [] }
          : await db.query(
              `SELECT oi.order_id, oi.menu_item_id, oi.quantity, oi.unit_price,
                      mi.name AS item_name, mc.name AS category_name
               FROM ${tbl('order_items')} oi
               LEFT JOIN ${tbl('menu_items')} mi ON mi.id = oi.menu_item_id
               LEFT JOIN ${tbl('menu_categories')} mc ON mc.id = mi.category_id
               WHERE oi.order_id = ANY($1::uuid[])
               ORDER BY oi.order_id, oi.created_at, oi.id`,
              [orderIds]
            );

      return {
        success: true,
        orders,
        orderItems: orderItemsResult.rows,
        expenses: expensesResult.rows,
        purchases: purchasesResult.rows,
        tables: tablesResult.rows,
        expenseCategories: categoriesResult.rows,
      };
    } catch (error) {
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to load local business report data.',
      };
    }
  });

  app.post('/api/orders/save', async (request, reply) => {
    const { tableNumber, addToExistingOrder = false, items } = request.body ?? {};
    let client;
    let transactionStarted = false;

    try {
      const branch = await resolveRestaurant(request);
      if (!Number.isInteger(tableNumber) || tableNumber <= 0) {
        throw new RequestError('tableNumber must be a positive integer.');
      }
      if (typeof addToExistingOrder !== 'boolean') {
        throw new RequestError('addToExistingOrder must be a boolean.');
      }

      const requestedItems = selectedOrderItems(items);
      client = await db.connect();
      await client.query('BEGIN');
      transactionStarted = true;

      const tableResult = await client.query(
        `SELECT id, restaurant_id, table_number, status
         FROM ${tbl('restaurant_tables')}
         WHERE restaurant_id = $1 AND table_number = $2
         LIMIT 1 FOR UPDATE`,
        [branch.id, tableNumber]
      );
      if (tableResult.rows.length === 0) {
        throw new RequestError('Table was not found for this branch.', 404);
      }

      const table = tableResult.rows[0];
      let order;

      if (addToExistingOrder) {
        const openOrderResult = await client.query(
          `SELECT id, restaurant_id, table_id, order_number, status,
                  subtotal, discount, tax, total, payment_status, created_at
           FROM ${tbl('orders')}
           WHERE restaurant_id = $1 AND table_id = $2 AND status = 'Open'
           ORDER BY created_at DESC, id DESC
           LIMIT 1 FOR UPDATE`,
          [branch.id, table.id]
        );
        order = openOrderResult.rows[0];
      }

      if (!order) {
        const newOrderResult = await client.query(
          `INSERT INTO ${tbl('orders')} (
             restaurant_id, table_id, status, subtotal, discount, tax, total, payment_status
           )
           VALUES ($1, $2, 'Open', 0, 0, 0, 0, 'Unpaid')
           RETURNING id, restaurant_id, table_id, order_number, status,
                     subtotal, discount, tax, total, payment_status, created_at`,
          [branch.id, table.id]
        );
        order = newOrderResult.rows[0];
      }

      const existingItemsResult = await client.query(
        `SELECT id, menu_item_id, price_type, quantity, unit_price, total_price
         FROM ${tbl('order_items')}
         WHERE order_id = $1 FOR UPDATE`,
        [order.id]
      );
      const existingItems = [...existingItemsResult.rows];

      for (const requestedItem of requestedItems) {
        const existingItem = existingItems.find(
          (item) => item.menu_item_id === requestedItem.menuItemId && item.price_type === requestedItem.priceType
        );
        if (existingItem) {
          const quantity = Number(existingItem.quantity) + requestedItem.quantity;
          const totalPrice = requestedItem.unitPrice * quantity;
          await client.query(
            `UPDATE ${tbl('order_items')} SET quantity = $1, unit_price = $2, total_price = $3 WHERE id = $4`,
            [quantity, requestedItem.unitPrice, totalPrice, existingItem.id]
          );
          existingItem.quantity = quantity;
          existingItem.unit_price = requestedItem.unitPrice;
          existingItem.total_price = totalPrice;
        } else {
          const insertedItemResult = await client.query(
            `INSERT INTO ${tbl('order_items')} (order_id, menu_item_id, price_type, quantity, unit_price, total_price)
             VALUES ($1, $2, $3, $4, $5, $6)
             RETURNING id, menu_item_id, price_type, quantity, unit_price, total_price`,
            [
              order.id,
              requestedItem.menuItemId,
              requestedItem.priceType,
              requestedItem.quantity,
              requestedItem.unitPrice,
              requestedItem.unitPrice * requestedItem.quantity,
            ]
          );
          existingItems.push(insertedItemResult.rows[0]);
        }
      }

      const totalsResult = await client.query(
        `SELECT COALESCE(SUM(total_price), 0) AS total FROM ${tbl('order_items')} WHERE order_id = $1`,
        [order.id]
      );
      const total = totalsResult.rows[0].total;

      const orderResult = await client.query(
        `UPDATE ${tbl('orders')} SET subtotal = $1, total = $1 WHERE id = $2
         RETURNING id, restaurant_id, table_id, order_number, status,
                   subtotal, discount, tax, total, payment_status, created_at, closed_at`,
        [total, order.id]
      );

      const updatedTableResult = await client.query(
        `UPDATE ${tbl('restaurant_tables')} SET status = 'occupied' WHERE id = $1
         RETURNING id, restaurant_id, table_number, table_name, status, is_active, created_at`,
        [table.id]
      );

      const orderItemsResult = await client.query(
        `SELECT oi.id, oi.order_id, oi.menu_item_id, mi.name AS item_name,
                oi.quantity, oi.unit_price, oi.total_price, oi.price_type,
                oi.sent_to_kitchen, oi.printed_quantity, oi.notes
         FROM ${tbl('order_items')} oi
         LEFT JOIN ${tbl('menu_items')} mi ON mi.id = oi.menu_item_id
         WHERE oi.order_id = $1
         ORDER BY oi.created_at, oi.id`,
        [order.id]
      );

      await client.query('COMMIT');
      transactionStarted = false;
      broadcastTablesChanged(branch.id, tableNumber);

      return {
        success: true,
        order: orderResult.rows[0],
        orderItems: orderItemsResult.rows,
        table: updatedTableResult.rows[0],
      };
    } catch (error) {
      if (transactionStarted) await client.query('ROLLBACK');
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to save the local order.',
      };
    } finally {
      client?.release();
    }
  });

  app.get('/api/users', async (request, reply) => {
    try {
      const branch = await resolveRestaurant(request);
      const result = await db.query(
        `SELECT ${localUserColumns} FROM ${tbl('users')} WHERE restaurant_id = $1 ORDER BY full_name`,
        [branch.id]
      );
      return { success: true, users: result.rows };
    } catch (error) {
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to load users.',
      };
    }
  });

  app.post('/api/users', async (request, reply) => {
    try {
      const branch = await resolveRestaurant(request);
      const user = readLocalUser(request.body);
      const result = await db.query(
        `INSERT INTO ${tbl('users')} (restaurant_id, full_name, username, password, phone, role)
         VALUES ($1, $2, $3, $4, $5, $6)
         RETURNING ${localUserColumns}`,
        [branch.id, user.fullName, user.username, user.password, user.phone, user.role]
      );
      reply.code(201);
      return { success: true, user: result.rows[0] };
    } catch (error) {
      app.log.error(error);
      if (error?.code === '23505') {
        reply.code(409);
        return { success: false, message: 'Username already exists.' };
      }
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to add user.',
      };
    }
  });

  app.delete('/api/users/:userId', async (request, reply) => {
    try {
      const branch = await resolveRestaurant(request);
      const result = await db.query(
        `DELETE FROM ${tbl('users')} WHERE id = $1 AND restaurant_id = $2 RETURNING id`,
        [request.params.userId, branch.id]
      );
      if (result.rowCount === 0) throw new RequestError('User was not found.', 404);
      return { success: true, user: result.rows[0] };
    } catch (error) {
      app.log.error(error);
      reply.code(
        error instanceof RequestError ? error.statusCode : error?.code === '22P02' ? 400 : 500
      );
      return {
        success: false,
        message:
          error instanceof RequestError
            ? error.message
            : error?.code === '22P02'
              ? 'Invalid user id.'
              : 'Failed to delete user.',
      };
    }
  });

  app.get('/api/restaurant/settings', async (request, reply) => {
    try {
      const branch = await resolveRestaurant(request);
      const result = await db.query(
        `SELECT logo_url FROM ${tbl('restaurant_settings')} WHERE restaurant_id = $1 LIMIT 1`,
        [branch.id]
      );
      return { success: true, settings: result.rows[0] ?? { logo_url: null } };
    } catch (error) {
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to load restaurant settings.',
      };
    }
  });

  app.post('/api/restaurant/logo', async (request, reply) => {
    try {
      await resolveRestaurant(request);
      const file = await request.file();
      if (!file) throw new RequestError('A logo image file is required.');

      const bytes = await file.toBuffer();
      const imageType = readImageType(bytes);
      const fileName = `${randomUUID()}.${imageType.extension}`;
      await writeFile(path.join(restaurantUploadDirectory, fileName), bytes, { flag: 'wx' });

      reply.code(201);
      return {
        success: true,
        imageUrl: `/uploads/restaurant/${fileName}`,
        contentType: imageType.contentType,
      };
    } catch (error) {
      app.log.error(error);
      const isTooLarge = error?.code === 'FST_REQ_FILE_TOO_LARGE';
      reply.code(isTooLarge ? 400 : error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: isTooLarge
          ? `Restaurant logos must be ${maxMenuImageBytes / (1024 * 1024)} MB or smaller.`
          : error instanceof RequestError
            ? error.message
            : 'Failed to upload restaurant logo.',
      };
    }
  });

  app.patch('/api/restaurant/settings/logo', async (request, reply) => {
    let client;
    let transactionStarted = false;
    try {
      const branch = await resolveRestaurant(request);
      const logoUrl = request.body?.logo_url;
      if (typeof logoUrl !== 'string' || !logoUrl.startsWith('/uploads/restaurant/')) {
        throw new RequestError('logo_url must be a local restaurant upload path.');
      }
      client = await db.connect();
      await client.query('BEGIN');
      transactionStarted = true;
      await client.query(`SELECT id FROM ${tbl('restaurants')} WHERE id = $1 FOR UPDATE`, [branch.id]);

      let result = await client.query(
        `UPDATE ${tbl('restaurant_settings')}
         SET logo_url = $1, updated_at = now()
         WHERE restaurant_id = $2
         RETURNING logo_url`,
        [logoUrl, branch.id]
      );
      if (result.rowCount === 0) {
        result = await client.query(
          `INSERT INTO ${tbl('restaurant_settings')} (restaurant_id, logo_url)
           VALUES ($1, $2)
           RETURNING logo_url`,
          [branch.id, logoUrl]
        );
      }
      await client.query('COMMIT');
      transactionStarted = false;
      return { success: true, settings: result.rows[0] };
    } catch (error) {
      if (transactionStarted) await client.query('ROLLBACK');
      app.log.error(error);
      reply.code(error instanceof RequestError ? error.statusCode : 500);
      return {
        success: false,
        message: error instanceof RequestError ? error.message : 'Failed to update restaurant logo.',
      };
    } finally {
      client?.release();
    }
  });

  app.post('/api/auth/login', async (request, reply) => {
    try {
      const {
        username,
        password,
        branch_code: branchCodeSnake,
        branchCode: branchCodeCamel,
        restaurant_code: restaurantCodeSnake,
        restaurant_id: restaurantIdSnake,
        restaurantId: restaurantIdCamel,
      } = request.body ?? {};

      if (!username || !password) {
        reply.code(400);
        return { success: false, message: 'Username and password are required' };
      }

      const reqRestaurantId = restaurantIdSnake ?? restaurantIdCamel;
      const reqBranchCode = branchCodeSnake ?? branchCodeCamel ?? restaurantCodeSnake;

      const branch =
        (typeof reqRestaurantId === 'string' && reqRestaurantId.trim()
          ? await lookupBranch({ restaurantId: reqRestaurantId.trim() })
          : typeof reqBranchCode === 'string' && reqBranchCode.trim()
            ? await lookupBranch({ branchCode: reqBranchCode.trim() })
            : await lookupBranch({
                restaurantId: defaultRestaurantId,
                branchCode: defaultBranchCode,
              }));

      if (!branch) {
        reply.code(404);
        return { success: false, message: 'Branch was not found or is inactive.' };
      }

      const result = await db.query(
        `SELECT id, restaurant_id, full_name, username, role, phone, email, is_active
         FROM ${tbl('users')}
         WHERE username = $1 AND password = $2 AND restaurant_id = $3 AND is_active = true
         LIMIT 1`,
        [username, password, branch.id]
      );

      if (result.rows.length === 0) {
        reply.code(401);
        return { success: false, message: 'Invalid username or password' };
      }

      const user = result.rows[0];
      const token = signPosToken(
        {
          userId: user.id,
          username: user.username,
          role: user.role,
          restaurantId: branch.id,
          branchCode: branch.branch_code ?? branch.restaurant_code,
          exp: Date.now() + 1000 * 60 * 60 * 24 * 7,
        },
        authSecret
      );

      return {
        success: true,
        token,
        branch: {
          id: branch.id,
          branch_code: branch.branch_code ?? branch.restaurant_code,
          restaurant_code: branch.restaurant_code,
          name: branch.name,
          hotel_integration_enabled: Boolean(branch.hotel_integration_enabled),
        },
        user,
      };
    } catch (error) {
      app.log.error(error);
      reply.code(500);
      return { success: false, message: 'Login failed' };
    }
  });

  return app;
}

const start = async () => {
  try {
    const app = await createPosServer();
    const port = Number(process.env.PORT || process.env.SERVER_PORT) || 8080;
    await app.listen({
      port,
      host: '0.0.0.0',
    });
    console.log(`AHO REST Server listening on port ${port} (schema: ${resolveDbSchema()})`);
  } catch (error) {
    console.error(error);
    process.exit(1);
  }
};

const isDirectEntry =
  process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href;

if (isDirectEntry) {
  start();
}
