export type Ctx = { company: any; userId: string; requestId: string; can: (p: string) => boolean; db: any };
export type Options = string[] | { table: string; label: string; value?: string; match?: Record<string, any> };
export type Field = {
  name: string; label: string; required?: boolean; options?: Options; bucket?: string; default?: any;
  type?: 'text' | 'number' | 'date' | 'datetime-local' | 'select' | 'textarea' | 'checkbox' | 'file' | 'lines';
  fields?: Field[]; fixed?: boolean; readOnly?: boolean;
};
export type Action = {
  label: string; perm: string; fields?: Field[]; confirm?: string;
  defaults?: (row: any) => any; show?: (row: any) => boolean; href?: (row: any) => string;
  rpc?: string; args?: (v: any, row: any, ctx: Ctx) => Record<string, any>;
  insert?: string; update?: string; match?: string[]; values?: (v: any, row: any, ctx: Ctx) => Record<string, any>;
  run?: (v: any, row: any, ctx: Ctx) => Promise<{ error: any }>;
};
export type Column = [path: string, label: string, format?: 'money' | 'date' | 'bool' | ((row: any) => string)];
export type Tab = { label: string; perm: string; table: string; select?: string; order?: string; match?: Record<string, any>; columns: Column[]; create?: Action; actions?: Action[] };
export type Module = { slug: string; title: string; icon: string; tabs: Tab[] };
