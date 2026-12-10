import oracledb from 'oracledb';

const connectString = process.env.ORACLE_CONNECT_STRING || '127.0.0.1:1521/FREEPDB1';
const user = process.env.ORACLE_USER?.toUpperCase();
let pool;

export const numberOut = { dir: oracledb.BIND_OUT, type: oracledb.NUMBER };
const objectRows = { outFormat: oracledb.OUT_FORMAT_OBJECT };

export async function connectDatabase() {
  if (user !== 'BH_STAFF_APP' || !process.env.ORACLE_PASSWORD) {
    throw new Error('Configure the BH_STAFF_APP runtime credentials in .env.');
  }
  pool = await oracledb.createPool({
    user, password: process.env.ORACLE_PASSWORD, connectString,
    poolMin: 0, poolMax: 4, poolIncrement: 1, queueTimeout: 10_000,
  });
  try {
    const identity = await query(`
      select sys_context('USERENV','SESSION_USER') as DB_USER,
             sys_context('USERENV','CON_NAME') as PDB
        from dual`);
    if (!pool.thin || identity[0]?.db_user !== 'BH_STAFF_APP' || identity[0]?.pdb !== 'FREEPDB1') {
      throw new Error('Expected the Thin BH_STAFF_APP connection to FREEPDB1.');
    }
  } catch (error) {
    await pool.close(0);
    throw error;
  }
}

export async function closeDatabase() {
  if (pool) await pool.close(5);
}

function lowerCase(row) {
  return Object.fromEntries(Object.entries(row).map(([key, value]) => [key.toLowerCase(), value]));
}

async function withConnection(operation, write = false) {
  const connection = await pool.getConnection();
  try {
    const result = await operation(connection);
    if (write) await connection.commit();
    return result;
  } catch (error) {
    if (write) await connection.rollback().catch(() => {});
    throw error;
  } finally {
    await connection.close();
  }
}

export function query(sql, binds = {}) {
  return withConnection(async (connection) => {
    const result = await connection.execute(sql, binds, { ...objectRows, maxRows: 200 });
    return result.rows.map(lowerCase);
  });
}

export function executeOperation(sql, binds) {
  return withConnection(async (connection) => {
    const result = await connection.execute(sql, binds);
    return result.outBinds;
  }, true);
}

export function searchCustomers(staffId, term) {
  return withConnection(async (connection) => {
    const result = await connection.execute(`
      begin best_holiday.bh_operations.find_customers(:staff, :term, :matches); end;`, {
      staff: staffId, term, matches: { dir: oracledb.BIND_OUT, type: oracledb.CURSOR },
    }, objectRows);
    const cursor = result.outBinds.matches;
    try {
      return (await cursor.getRows(50)).map(lowerCase);
    } finally {
      await cursor.close();
    }
  });
}

export function createBooking(staffId, input) {
  return withConnection(async (connection) => {
    const List = await connection.getDbObjectClass('SYS.ODCINUMBERLIST');
    const result = await connection.execute(`
      begin best_holiday.bh_operations.create_booking(
        :staff, :lead, :departure, to_date(:bookedOn,'FXYYYY-MM-DD'),
        :passengers, :rooms, :bookingId, p_agent => :agent); end;`, {
      staff: staffId, lead: input.lead, departure: input.departure, bookedOn: input.bookedOn,
      passengers: new List(input.passengers), rooms: new List(input.rooms),
      bookingId: numberOut, agent: input.agent,
    });
    return result.outBinds.bookingId;
  }, true);
}
