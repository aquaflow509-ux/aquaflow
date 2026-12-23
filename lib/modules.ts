import type { Action, Field, Module } from './types';
import { today } from './format';

const f = (name: string, label: string, type: Field['type'] = 'text', extra: Partial<Field> = {}): Field => ({ name, label, type, ...extra });
const req = (name: string, label: string, type: Field['type'] = 'text', extra: Partial<Field> = {}) => f(name, label, type, { required: true, ...extra });
const pick = (name: string, label: string, table: string, col: string, extra: Partial<Field> = {}, match?: Record<string, any>) =>
  f(name, label, 'select', { options: { table, label: col, match }, ...extra });

const product = pick('product_id', 'Product', 'products', 'name', { required: true });
const warehouse = (name = 'warehouse_id', label = 'Warehouse') => pick(name, label, 'warehouses', 'name', { required: true }, { is_transit: false });
const material = pick('material_id', 'Material', 'raw_materials', 'name', { required: true });
const supplier = pick('supplier_id', 'Supplier', 'suppliers', 'name', { required: true });
const customer = pick('customer_id', 'Customer', 'customers', 'name', { required: true });
const vehicle = (required = true) => pick('vehicle_id', 'Vehicle', 'vehicles', 'registration', { required });
const staff = (name: string, label: string, required = false) => pick(name, label, 'employees', 'full_name', { required });
const method = req('method', 'Paid by', 'select', { options: ['cash', 'momo', 'bank'], default: 'cash' });
const category = (options: string[]) => options;
const purchaseLines = req('items', 'Materials', 'lines', { fields: [material, req('quantity', 'Quantity', 'number'), req('amount', 'Line cost', 'number')] });
const reason = req('reason', 'Reason', 'textarea');

// Simple master-data create + edit on one table, stamped with the company.
const master = (table: string, perm: string, fields: Field[], match = ['id']): { create: Action; actions: Action[] } => ({
  create: { label: 'Add', perm, fields, insert: table, values: (v, _r, c) => ({ ...v, company_id: c.company.id }) },
  actions: [{ label: 'Edit', perm, fields, update: table, match, defaults: r => r, values: v => v }],
});

const employeeFields = [req('full_name', 'Full name'), f('phone', 'Phone'), f('address', 'Address'),
  req('department', 'Department', 'select', { options: category(['Production', 'Sales', 'Accounts', 'Warehouse', 'Distribution', 'Administration']) }),
  f('position', 'Position'), f('hired_on', 'Employment date', 'date'), req('salary', 'Monthly salary', 'number'),
  req('status', 'Status', 'select', { options: ['active', 'suspended', 'left'], default: 'active' })];
const saveEmployee = async (v: any, row: any, c: any) => {
  const { salary, ...e } = v;
  const res = row ? await c.db.from('employees').update(e).eq('id', row.id).select('id').single()
                  : await c.db.from('employees').insert({ ...e, company_id: c.company.id }).select('id').single();
  if (res.error) return res;
  return c.db.from('employee_pay').upsert({ company_id: c.company.id, employee_id: res.data.id, salary });
};
const userFields = [req('full_name', 'Full name'), pick('role_id', 'Role', 'roles', 'name', { required: true }), staff('employee_id', 'Linked employee (needed for drivers)')];

export const modules: Module[] = [
  { slug: 'production', title: 'Production', icon: 'Factory', tabs: [
    { label: 'Batches', perm: 'production.view', table: 'production_batches', select: '*,products(name)', order: 'created_at',
      columns: [['batch_no', 'Batch'], ['production_date', 'Date', 'date'], ['products.name', 'Product'], ['bags_produced', 'Bags'], ['bags_rejected', 'Rejected'], ['total_sachets', 'Sachets'], ['machine', 'Machine'], ['downtime_minutes', 'Downtime (min)'], ['status', 'Status']],
      create: { label: 'Record batch', perm: 'production.record', rpc: 'record_batch',
        fields: [product, warehouse(), req('production_date', 'Date', 'date', { default: today() }), req('bags_produced', 'Bags produced', 'number'), f('bags_rejected', 'Rejected bags', 'number'), f('sachets_rejected', 'Rejected sachets', 'number'),
          f('started_at', 'Start time', 'datetime-local'), f('ended_at', 'End time', 'datetime-local'), pick('machine', 'Machine', 'machines', 'name', { options: { table: 'machines', label: 'name', value: 'name' } }), f('operator_name', 'Operator'), f('supervisor_name', 'Supervisor'),
          f('downtime_minutes', 'Downtime (minutes)', 'number'), f('downtime_reason', 'Reason for stoppage'), f('notes', 'Notes', 'textarea'),
          req('materials', 'Raw materials used', 'lines', { fields: [material, req('quantity', 'Quantity', 'number')] }), f('other_cost', 'Other production expenses', 'number'), method],
        args: ({ materials, other_cost, method, ...p }, _r, c) => ({ p_request: c.requestId, p, p_materials: materials, p_other_cost: other_cost ?? 0, p_method: method }) },
      actions: [true, false].map(ok => ({ label: ok ? 'Approve' : 'Reject', perm: 'production.approve', rpc: 'inspect_batch', show: (r: any) => r.status === 'pending',
        fields: [f('remarks', 'Inspection remarks', 'textarea')], args: (v: any, r: any) => ({ p_batch: r.id, p_approve: ok, p_remarks: v.remarks }) })) },
    { label: 'Quality tests', perm: 'production.view', table: 'quality_tests', select: '*,production_batches(batch_no)', order: 'tested_on',
      columns: [['production_batches.batch_no', 'Batch'], ['tested_on', 'Date', 'date'], ['inspector', 'Inspector'], ['ph', 'pH'], ['tds_ppm', 'TDS ppm'], ['residual_chlorine', 'Chlorine'], ['microbial_result', 'Microbial'], ['result', 'Result']],
      create: { label: 'Add test', perm: 'production.approve', insert: 'quality_tests', values: (v, _r, c) => ({ ...v, company_id: c.company.id }),
        fields: [pick('batch_id', 'Batch', 'production_batches', 'batch_no', { required: true }), req('tested_on', 'Date', 'date', { default: today() }), req('inspector', 'Inspector'), f('treatment_checks', 'Treatment checks', 'textarea'),
          f('ph', 'pH', 'number'), f('tds_ppm', 'TDS (ppm)', 'number'), f('residual_chlorine', 'Residual chlorine', 'number'), f('microbial_result', 'Microbial result'), req('result', 'Result', 'select', { options: ['pass', 'fail'] }), f('remarks', 'Remarks', 'textarea')] } },
    { label: 'Machines', perm: 'production.view', table: 'machines', order: 'name', columns: [['name', 'Machine']], ...master('machines', 'maintenance.manage', [req('name', 'Machine name')]) },
    { label: 'Maintenance', perm: 'production.view', table: 'machine_maintenance', select: '*,machines(name)', order: 'done_on',
      columns: [['machines.name', 'Machine'], ['done_on', 'Date', 'date'], ['kind', 'Type'], ['repairs', 'Repairs'], ['cost', 'Cost', 'money'], ['technician', 'Technician'], ['next_due', 'Next due', 'date'], ['downtime_minutes', 'Downtime (min)']],
      create: { label: 'Record maintenance', perm: 'maintenance.manage', rpc: 'record_maintenance',
        fields: [pick('machine_id', 'Machine', 'machines', 'name', { required: true }), req('done_on', 'Date', 'date', { default: today() }), req('kind', 'Type', 'select', { options: ['service', 'repair', 'inspection'] }), f('repairs', 'Repairs done', 'textarea'), f('cost', 'Cost', 'number'), f('technician', 'Technician'), f('next_due', 'Next maintenance', 'date'), f('downtime_minutes', 'Downtime (minutes)', 'number'), method],
        args: ({ method, ...p }, _r, c) => ({ p_request: c.requestId, p, p_method: method }) } },
  ] },
  { slug: 'purchasing', title: 'Materials & Purchasing', icon: 'Package', tabs: [
    { label: 'Materials', perm: 'production.view', table: 'raw_materials', select: '*,suppliers(name),material_costs(avg_cost,stock_value)', order: 'name',
      columns: [['code', 'Code'], ['name', 'Material'], ['unit', 'Unit'], ['quantity', 'In stock'], ['reorder_level', 'Reorder at'], ['', 'Level', r => Number(r.quantity) <= Number(r.reorder_level) ? 'Low' : 'OK'], ['material_costs.avg_cost', 'Unit cost', 'money'], ['material_costs.stock_value', 'Value', 'money'], ['suppliers.name', 'Supplier']],
      ...((m) => ({ create: m.create, actions: [...m.actions, { label: 'Opening stock', perm: 'accounting.journal', rpc: 'opening_material', fields: [req('quantity', 'Quantity on hand', 'number'), req('value', 'Total cost of that quantity', 'number')], args: (v: any, r: any, c: any) => ({ p_request: c.requestId, p_material: r.id, p_quantity: v.quantity, p_value: v.value }) }] }))(master('raw_materials', 'purchasing.receive', [req('code', 'Product code'), req('name', 'Name'), req('unit', 'Unit (kg, roll, litre)'), f('reorder_level', 'Reorder level', 'number', { default: 0 }), pick('supplier_id', 'Supplier', 'suppliers', 'name')])) },
    { label: 'Suppliers', perm: 'purchasing.view', table: 'suppliers', order: 'name', columns: [['name', 'Supplier'], ['phone', 'Phone']], ...master('suppliers', 'purchasing.receive', [req('name', 'Name'), f('phone', 'Phone')]) },
    { label: 'Purchase orders', perm: 'purchasing.view', table: 'purchase_orders', select: '*,suppliers(name)', order: 'created_at',
      columns: [['number', 'Order'], ['created_at', 'Date', 'date'], ['suppliers.name', 'Supplier'], ['total', 'Total', 'money'], ['status', 'Status']],
      create: { label: 'New order', perm: 'purchasing.receive', rpc: 'create_purchase_order', fields: [supplier, purchaseLines], args: (v, _r, c) => ({ p_request: c.requestId, p_supplier: v.supplier_id, p_items: v.items }) },
      actions: [
        { label: 'Receive', perm: 'purchasing.receive', rpc: 'receive_purchase_order', show: r => r.status === 'open', fields: [f('invoice', 'Supplier invoice no.')], args: (v, r, c) => ({ p_request: c.requestId, p_order: r.id, p_invoice: v.invoice }) },
        { label: 'Cancel', perm: 'purchasing.receive', rpc: 'cancel_purchase_order', show: r => r.status === 'open', confirm: 'Cancel this purchase order?', args: (_v, r) => ({ p_order: r.id }) }] },
    { label: 'Goods received', perm: 'finance.view', table: 'goods_receipts', select: '*,suppliers(name)', order: 'created_at',
      columns: [['number', 'GRN'], ['created_at', 'Date', 'date'], ['suppliers.name', 'Supplier'], ['supplier_invoice', 'Invoice'], ['total', 'Total', 'money'], ['paid', 'Paid', 'money'], ['', 'Balance', r => (r.total - r.paid).toFixed(2)]],
      create: { label: 'Receive goods', perm: 'purchasing.receive', rpc: 'receive_goods', fields: [supplier, f('invoice', 'Supplier invoice no.'), purchaseLines], args: (v, _r, c) => ({ p_request: c.requestId, p_supplier: v.supplier_id, p_invoice: v.invoice, p_items: v.items }) },
      actions: [{ label: 'Pay supplier', perm: 'finance.pay', rpc: 'pay_supplier', show: r => Number(r.paid) < Number(r.total), fields: [req('amount', 'Amount', 'number'), method], args: (v, r, c) => ({ p_request: c.requestId, p_receipt: r.id, p_amount: v.amount, p_method: v.method }) }] },
  ] },
  { slug: 'inventory', title: 'Inventory', icon: 'Boxes', tabs: [
    { label: 'Stock', perm: 'inventory.view', table: 'inventory_balances', select: '*,products(name,min_stock),warehouses(name)', order: 'bags',
      columns: [['products.name', 'Product'], ['warehouses.name', 'Location'], ['bags', 'Bags'], ['products.min_stock', 'Minimum']],
      create: { label: 'Stocktake / damage', perm: 'inventory.adjust', rpc: 'adjust_stock',
        fields: [warehouse(), product, req('reason', 'Type', 'select', { options: ['damage', 'stocktake'] }), req('bags', 'Change in bags (negative removes)', 'number'), req('note', 'Note', 'textarea')],
        args: (v, _r, c) => ({ p_request: c.requestId, p_warehouse: v.warehouse_id, p_product: v.product_id, p_bags: v.bags, p_reason: v.reason, p_note: v.note }) },
      actions: [{ label: 'Transfer', perm: 'inventory.adjust', rpc: 'transfer_stock', show: r => r.warehouses?.name !== 'In transit', fields: [warehouse('to', 'Move to'), req('bags', 'Bags', 'number')], args: (v, r, c) => ({ p_request: c.requestId, p_from: r.warehouse_id, p_to: v.to, p_product: r.product_id, p_bags: v.bags }) }] },
    { label: 'Movements', perm: 'inventory.view', table: 'inventory_movements', select: '*,products(name),warehouses(name)', order: 'created_at',
      columns: [['created_at', 'Date', 'date'], ['products.name', 'Product'], ['warehouses.name', 'Location'], ['reason', 'Reason'], ['bags', 'Bags'], ['note', 'Note']] },
    { label: 'Products', perm: 'inventory.view', table: 'products', order: 'name',
      columns: [['code', 'Code'], ['name', 'Product'], ['sachet_ml', 'Sachet ml'], ['sachets_per_bag', 'Per bag'], ['wholesale_price', 'Wholesale', 'money'], ['retail_price', 'Retail', 'money'], ['min_stock', 'Minimum'], ['active', 'Active', 'bool']],
      ...((m) => ({ create: m.create, actions: [...m.actions, { label: 'Opening stock', perm: 'accounting.journal', rpc: 'opening_stock', fields: [warehouse(), req('bags', 'Bags on hand', 'number'), req('value', 'Total cost of those bags', 'number')], args: (v: any, r: any, c: any) => ({ p_request: c.requestId, p_warehouse: v.warehouse_id, p_product: r.id, p_bags: v.bags, p_value: v.value }) }] }))(master('products', 'settings.manage', [req('code', 'Product code'), req('name', 'Name'), req('sachet_ml', 'Sachet size (ml)', 'number', { default: 500 }), req('sachets_per_bag', 'Sachets per bag', 'number', { default: 30 }), req('wholesale_price', 'Wholesale price per bag', 'number'), req('retail_price', 'Retail price per bag', 'number'), f('min_stock', 'Minimum stock (bags)', 'number', { default: 0 }), f('active', 'Active', 'checkbox', { default: true })])) },
    { label: 'Locations', perm: 'inventory.view', table: 'warehouses', match: { is_transit: false }, order: 'name', columns: [['name', 'Name'], ['location', 'Location'], ['active', 'Active', 'bool']],
      ...master('warehouses', 'settings.manage', [req('name', 'Name'), f('location', 'Location'), f('active', 'Active', 'checkbox', { default: true })]) },
  ] },
  { slug: 'sales', title: 'Sales', icon: 'Receipt', tabs: [
    { label: 'Invoices', perm: 'sales.view', table: 'sales', select: '*,customers(name)', order: 'created_at',
      columns: [['receipt_no', 'Receipt'], ['created_at', 'Date', 'date'], ['customers.name', 'Customer'], ['total', 'Total', 'money'], ['paid', 'Paid', 'money'], ['', 'Balance', r => r.status === 'void' ? '0.00' : (r.total - r.paid).toFixed(2)], ['status', 'Status']],
      actions: [
        { label: 'Receipt', perm: 'sales.view', href: r => `/receipt/${r.id}` },
        { label: 'Take payment', perm: 'sales.receive_payment', rpc: 'receive_payment', show: r => r.status === 'completed' && Number(r.paid) < Number(r.total), fields: [req('amount', 'Amount', 'number'), method, f('reference', 'Reference')], args: (v, r, c) => ({ p_request: c.requestId, p_sale: r.id, p_amount: v.amount, p_method: v.method, p_reference: v.reference }) },
        { label: 'Void', perm: 'sales.void', rpc: 'void_sale', show: r => r.status === 'completed', fields: [reason], args: (v, r) => ({ p_sale: r.id, p_reason: v.reason }) }] },
    { label: 'Payments', perm: 'sales.view', table: 'payments', select: '*,sales(receipt_no),payment_reversals(reason)', order: 'created_at',
      columns: [['created_at', 'Date', 'date'], ['sales.receipt_no', 'Receipt'], ['amount', 'Amount', 'money'], ['method', 'Method'], ['reference', 'Reference'], ['', 'State', r => (Array.isArray(r.payment_reversals) ? r.payment_reversals.length : r.payment_reversals) ? 'Reversed' : 'OK']],
      actions: [{ label: 'Reverse', perm: 'sales.void', rpc: 'reverse_payment', show: r => !r.at_sale && !(Array.isArray(r.payment_reversals) ? r.payment_reversals.length : r.payment_reversals), fields: [reason], args: (v, r) => ({ p_payment: r.id, p_reason: v.reason }) }] },
  ] },
  { slug: 'customers', title: 'Customers', icon: 'Users', tabs: [
    { label: 'Customers', perm: 'sales.view', table: 'customers', order: 'name',
      columns: [['name', 'Name'], ['business_name', 'Business'], ['phone', 'Phone'], ['location', 'Location'], ['category', 'Category'], ['credit_limit', 'Credit limit', 'money'], ['active', 'Active', 'bool']],
      ...(() => { const m = master('customers', 'customers.manage', [req('name', 'Name'), f('business_name', 'Business name'), f('phone', 'Phone'), f('location', 'Location'), req('category', 'Category', 'select', { options: ['walk_in', 'wholesale', 'distributor', 'retailer', 'shop', 'institution'] }), f('credit_limit', 'Credit limit', 'number', { default: 0 }), f('active', 'Active', 'checkbox', { default: true })]);
        return { create: m.create, actions: [{ label: 'Statement', perm: 'sales.view', href: (r: any) => `/statement/${r.id}` }, ...m.actions] }; })() },
    { label: 'Special prices', perm: 'sales.view', table: 'customer_prices', select: '*,customers(name),products(name)', order: 'price',
      columns: [['customers.name', 'Customer'], ['products.name', 'Product'], ['price', 'Price per bag', 'money']],
      ...master('customer_prices', 'settings.manage', [customer, product, req('price', 'Price per bag', 'number')], ['customer_id', 'product_id']) },
  ] },
  { slug: 'deliveries', title: 'Deliveries', icon: 'Truck', tabs: [
    { label: 'Deliveries', perm: '', table: 'deliveries', select: '*,customers(name),vehicles(registration),driver:employees!deliveries_driver_fk(full_name),delivery_items(product_id,bags,delivered,products(name))', order: 'created_at',
      columns: [['number', 'No.'], ['created_at', 'Date', 'date'], ['customers.name', 'Customer'], ['destination', 'Destination'], ['vehicles.registration', 'Vehicle'], ['driver.full_name', 'Driver'], ['', 'Load', r => (r.delivery_items || []).map((i: any) => `${i.bags} ${i.products?.name}`).join(', ')], ['status', 'Status']],
      create: { label: 'New delivery', perm: 'delivery.manage', rpc: 'create_delivery',
        fields: [customer, warehouse(), req('destination', 'Destination'), req('price_type', 'Pricing', 'select', { options: ['wholesale', 'retail'], default: 'wholesale' }), vehicle(false), staff('driver_id', 'Driver'), staff('assistant_id', 'Assistant'),
          req('items', 'Products', 'lines', { fields: [product, req('bags', 'Bags', 'number')] })],
        args: ({ items, ...p }, _r, c) => ({ p_request: c.requestId, p, p_items: items }) },
      actions: [
        { label: 'Assign', perm: 'delivery.manage', rpc: 'assign_delivery', show: r => ['pending', 'assigned'].includes(r.status), defaults: r => r, fields: [vehicle(), staff('driver_id', 'Driver', true), staff('assistant_id', 'Assistant')], args: (v, r) => ({ p_delivery: r.id, p_vehicle: v.vehicle_id, p_driver: v.driver_id, p_assistant: v.assistant_id }) },
        { label: 'Load', perm: 'delivery.manage', rpc: 'set_delivery_status', show: r => r.status === 'assigned', confirm: 'Move this stock from the warehouse onto the vehicle?', args: (_v, r) => ({ p_delivery: r.id, p_status: 'loaded' }) },
        { label: 'Start trip', perm: '', rpc: 'set_delivery_status', show: r => r.status === 'loaded', confirm: 'Mark as in transit?', args: (_v, r) => ({ p_delivery: r.id, p_status: 'in_transit' }) },
        { label: 'Complete', perm: 'delivery.manage', rpc: 'complete_delivery', show: r => ['loaded', 'in_transit'].includes(r.status),
          defaults: r => ({ items: r.delivery_items.map((i: any) => ({ product_id: i.product_id, bags: i.bags })), paid: 0 }),
          fields: [req('items', 'Quantity delivered', 'lines', { fixed: true, fields: [{ ...product, readOnly: true }, req('bags', 'Bags delivered', 'number')] }), f('paid', 'Money collected', 'number'), method],
          args: (v, r, c) => ({ p_request: c.requestId, p_delivery: r.id, p_items: v.items, p_paid: v.paid ?? 0, p_method: v.method }) },
        { label: 'Inspect returns', perm: 'inventory.adjust', rpc: 'inspect_return', show: r => ['partially_delivered', 'returned'].includes(r.status) && !r.returns_inspected,
          defaults: r => ({ items: r.delivery_items.filter((i: any) => i.bags > i.delivered).map((i: any) => ({ product_id: i.product_id, good: i.bags - i.delivered, damaged: 0 })) }),
          fields: [req('items', 'Returned stock', 'lines', { fixed: true, fields: [{ ...product, readOnly: true }, req('good', 'Good', 'number'), req('damaged', 'Damaged', 'number')] })], args: (v, r) => ({ p_delivery: r.id, p_items: v.items }) },
        { label: 'Cancel', perm: 'delivery.manage', rpc: 'set_delivery_status', show: r => ['pending', 'assigned'].includes(r.status), confirm: 'Cancel this delivery?', args: (_v, r) => ({ p_delivery: r.id, p_status: 'cancelled' }) }] },
  ] },
  { slug: 'fleet', title: 'Vehicles', icon: 'Car', tabs: [
    { label: 'Vehicles', perm: 'delivery.view', table: 'vehicles', select: '*,employees(full_name)', order: 'registration',
      columns: [['registration', 'Registration'], ['type', 'Type'], ['capacity_bags', 'Capacity (bags)'], ['employees.full_name', 'Driver'], ['insurance_expiry', 'Insurance', 'date'], ['roadworthy_expiry', 'Roadworthy', 'date'], ['status', 'Status']],
      ...master('vehicles', 'fleet.manage', [req('registration', 'Registration number'), f('type', 'Vehicle type'), req('capacity_bags', 'Capacity (bags)', 'number'), staff('driver_id', 'Assigned driver'), f('insurance_expiry', 'Insurance expiry', 'date'), f('roadworthy_expiry', 'Roadworthy expiry', 'date'), req('status', 'Status', 'select', { options: ['available', 'in_use', 'maintenance', 'retired'], default: 'available' })]) },
    { label: 'Fuel & maintenance', perm: 'fleet.manage', table: 'vehicle_logs', select: '*,vehicles(registration)', order: 'done_on',
      columns: [['done_on', 'Date', 'date'], ['vehicles.registration', 'Vehicle'], ['kind', 'Type'], ['litres', 'Litres'], ['odometer_km', 'Mileage (km)'], ['amount', 'Amount', 'money'], ['note', 'Note']],
      create: { label: 'Record cost', perm: 'fleet.manage', rpc: 'record_vehicle_cost',
        fields: [vehicle(), pick('delivery_id', 'Delivery (if any)', 'deliveries', 'number'), req('kind', 'Type', 'select', { options: ['fuel', 'maintenance', 'repair', 'other'] }), req('done_on', 'Date', 'date', { default: today() }), req('amount', 'Amount', 'number'), f('litres', 'Litres', 'number'), f('odometer_km', 'Odometer (km)', 'number'), f('note', 'Note'), method],
        args: ({ method, ...p }, _r, c) => ({ p_request: c.requestId, p, p_method: method }) } },
  ] },
  { slug: 'expenses', title: 'Expenses', icon: 'Wallet', tabs: [
    { label: 'Expenses', perm: 'expenses.create', table: 'expenses', select: '*,accounts(name)', order: 'expense_date',
      columns: [['expense_date', 'Date', 'date'], ['title', 'Title'], ['accounts.name', 'Category'], ['amount', 'Amount', 'money'], ['method', 'Method'], ['recipient', 'Recipient'], ['status', 'Status']],
      create: { label: 'New expense', perm: 'expenses.create', rpc: 'submit_expense',
        fields: [req('title', 'Title'), pick('account_id', 'Category', 'accounts', 'name', { required: true }, { type: 'expense' }), req('amount', 'Amount', 'number'), req('expense_date', 'Date', 'date', { default: today() }), method, f('recipient', 'Recipient'), f('description', 'Description', 'textarea'), f('receipt', 'Receipt attachment', 'file', { bucket: 'receipts' })],
        args: (v, _r, c) => ({ p_request: c.requestId, p_title: v.title, p_account: v.account_id, p_amount: v.amount, p_date: v.expense_date, p_method: v.method, p_recipient: v.recipient, p_description: v.description, p_receipt_path: v.receipt }) },
      actions: [
        ...[true, false].map(ok => ({ label: ok ? 'Approve' : 'Reject', perm: 'expenses.approve', rpc: 'decide_expense', show: (r: any) => r.status === 'pending', confirm: ok ? 'Approve and post this expense?' : 'Reject this expense?', args: (_v: any, r: any) => ({ p_expense: r.id, p_approve: ok }) })),
        { label: 'View receipt', perm: 'expenses.create', show: r => !!r.receipt_path, run: async (_v, r, c) => { const { data, error } = await c.db.storage.from('receipts').createSignedUrl(r.receipt_path, 120); if (data) window.location.assign(data.signedUrl); return { error }; } }] },
  ] },
  { slug: 'accounting', title: 'Accounting', icon: 'Landmark', tabs: [
    { label: 'Journal', perm: 'finance.view', table: 'journal_entries', select: '*,journal_lines(debit,credit,accounts(name))', order: 'created_at',
      columns: [['entry_date', 'Date', 'date'], ['memo', 'Memo'], ['', 'Lines', r => r.journal_lines.map((l: any) => `${Number(l.debit) ? 'Dr' : 'Cr'} ${l.accounts.name} ${Number(l.debit) || Number(l.credit)}`).join(' · ')]],
      create: { label: 'Manual journal', perm: 'accounting.journal', rpc: 'post_journal',
        fields: [req('date', 'Date', 'date', { default: today() }), req('memo', 'Memo'), req('lines', 'Lines (debits must equal credits)', 'lines', { fields: [pick('account', 'Account', 'accounts', 'name', { required: true }), f('debit', 'Debit', 'number'), f('credit', 'Credit', 'number')] })],
        args: (v, _r, c) => ({ p_request: c.requestId, p_date: v.date, p_memo: v.memo, p_lines: v.lines }) } },
    { label: 'Chart of accounts', perm: 'finance.view', table: 'accounts', order: 'code', columns: [['code', 'Code'], ['name', 'Account'], ['type', 'Type'], ['is_money', 'Cash account', 'bool']] },
    { label: 'Reconciliation', perm: 'finance.view', table: 'reconciliations', select: '*,accounts(name)', order: 'statement_date',
      columns: [['statement_date', 'Date', 'date'], ['accounts.name', 'Account'], ['statement_balance', 'Statement', 'money'], ['book_balance', 'Books', 'money'], ['difference', 'Difference', 'money'], ['note', 'Note']],
      create: { label: 'Reconcile', perm: 'accounting.journal', rpc: 'reconcile', fields: [pick('account_id', 'Account', 'accounts', 'name', { required: true }, { is_money: true }), req('date', 'Statement date', 'date', { default: today() }), req('balance', 'Statement balance', 'number'), f('note', 'Note')], args: v => ({ p_account: v.account_id, p_date: v.date, p_balance: v.balance, p_note: v.note }) } },
    { label: 'Fixed assets', perm: 'finance.view', table: 'fixed_assets', order: 'bought_on',
      columns: [['name', 'Asset'], ['bought_on', 'Bought', 'date'], ['cost', 'Cost', 'money'], ['depreciated', 'Depreciated', 'money'], ['', 'Book value', r => (r.cost - r.depreciated).toFixed(2)], ['life_months', 'Life (months)']],
      create: { label: 'Add asset', perm: 'assets.manage', rpc: 'add_asset', fields: [req('name', 'Asset'), req('date', 'Purchase date', 'date', { default: today() }), req('cost', 'Cost', 'number'), f('salvage', 'Salvage value', 'number'), req('life', 'Useful life (months)', 'number'), method], args: (v, _r, c) => ({ p_request: c.requestId, p_name: v.name, p_date: v.date, p_cost: v.cost, p_salvage: v.salvage ?? 0, p_life: v.life, p_method: v.method }) },
      actions: [{ label: 'Run depreciation', perm: 'assets.manage', rpc: 'run_depreciation', fields: [req('month', 'Month (any day in it) — applies to all assets', 'date', { default: today() })], args: v => ({ p_month: v.month }) }] },
    { label: 'Period close', perm: 'finance.view', table: 'period_closes', order: 'closed_through', columns: [['closed_through', 'Closed through', 'date']],
      create: { label: 'Close period', perm: 'accounting.close', rpc: 'close_period', fields: [req('through', 'Close everything up to', 'date')], args: v => ({ p_through: v.through }) } },
  ] },
  { slug: 'payroll', title: 'Staff & Payroll', icon: 'IdCard', tabs: [
    { label: 'Employees', perm: 'payroll.manage', table: 'employees', select: '*,employee_pay(salary)', order: 'full_name',
      columns: [['full_name', 'Name'], ['phone', 'Phone'], ['department', 'Department'], ['position', 'Position'], ['hired_on', 'Hired', 'date'], ['employee_pay.salary', 'Salary', 'money'], ['status', 'Status']],
      create: { label: 'Add employee', perm: 'payroll.manage', fields: employeeFields, run: (v, _r, c) => saveEmployee(v, null, c) },
      actions: [{ label: 'Edit', perm: 'payroll.manage', fields: employeeFields, defaults: r => ({ ...r, salary: r.employee_pay?.salary }), run: saveEmployee }] },
    { label: 'Payroll history', perm: 'payroll.manage', table: 'payroll', select: '*,employees(full_name)', order: 'month',
      columns: [['month', 'Month', 'date'], ['employees.full_name', 'Employee'], ['salary', 'Salary', 'money'], ['allowances', 'Allowances', 'money'], ['deductions', 'Deductions', 'money'], ['net', 'Net paid', 'money']],
      create: { label: 'Run payroll', perm: 'payroll.manage', rpc: 'run_payroll',
        fields: [req('month', 'Month (any day in it)', 'date', { default: today() }), req('lines', 'Employees', 'lines', { fields: [staff('employee_id', 'Employee', true), f('allowances', 'Allowances', 'number'), f('deductions', 'Deductions', 'number')] }), method],
        args: v => ({ p_month: v.month, p_lines: v.lines, p_method: v.method }) } },
  ] },
  { slug: 'users', title: 'Users & Audit', icon: 'ShieldCheck', tabs: [
    { label: 'Users', perm: 'users.manage', table: 'profiles', select: '*,roles(name)', order: 'full_name',
      columns: [['full_name', 'Name'], ['roles.name', 'Role'], ['active', 'Active', 'bool']],
      create: { label: 'Add user', perm: 'users.manage', insert: 'profiles', values: (v, _r, c) => ({ ...v, company_id: c.company.id }), fields: [req('user_id', 'User ID (copy from Supabase → Authentication)'), ...userFields] },
      actions: [{ label: 'Edit', perm: 'users.manage', update: 'profiles', match: ['user_id'], defaults: r => r, values: v => v, fields: [...userFields, f('active', 'Active', 'checkbox')] }] },
    { label: 'Audit log', perm: 'audit.view', table: 'audit_logs', order: 'created_at', columns: [['created_at', 'When', 'date'], ['action', 'Action'], ['table_name', 'Record type'], ['', 'Details', r => JSON.stringify(r.record).slice(0, 160)]] },
  ] },
];
