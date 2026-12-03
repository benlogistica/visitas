-- =============================================================================
-- Sprint 9.32.490 — pacote de ajustes pedidos pela Paula (reunião comercial)
-- =============================================================================

begin;

-- 1) Cadastros em CAIXA ALTA (instituições e profissionais) ---------------------
--    Antes de converter, guarda o texto original (dá para desfazer se precisar).
create table if not exists public.backup_nomes_caixa_alta (
  tabela text not null, registro_id text not null, campo text not null, valor text,
  guardado_em timestamptz not null default now());
revoke all on public.backup_nomes_caixa_alta from anon, authenticated;

insert into public.backup_nomes_caixa_alta (tabela, registro_id, campo, valor)
select 'instituicoes', id::text, c.campo, c.valor
  from public.instituicoes i
  cross join lateral (values ('nome', i.nome::text), ('razao_social', i.razao_social::text),
                             ('logradouro', i.logradouro::text), ('bairro', i.bairro::text),
                             ('cidade', i.cidade::text)) as c(campo, valor)
 where c.valor is not null and c.valor <> upper(c.valor);
insert into public.backup_nomes_caixa_alta (tabela, registro_id, campo, valor)
select 'profissionais', id::text, 'nome', nome from public.profissionais
 where nome is not null and nome <> upper(nome);

create or replace function public.caixa_alta_instituicoes()
returns trigger language plpgsql as $fn$
begin
  new.nome         := upper(btrim(new.nome));
  new.razao_social := upper(btrim(new.razao_social));
  new.logradouro   := upper(btrim(new.logradouro));
  new.bairro       := upper(btrim(new.bairro));
  new.cidade       := upper(btrim(new.cidade));
  return new;
end $fn$;
drop trigger if exists caixa_alta_instituicoes on public.instituicoes;
create trigger caixa_alta_instituicoes before insert or update on public.instituicoes
  for each row execute function public.caixa_alta_instituicoes();

create or replace function public.caixa_alta_profissionais()
returns trigger language plpgsql as $fn$
begin
  new.nome := upper(btrim(new.nome));
  return new;
end $fn$;
drop trigger if exists caixa_alta_profissionais on public.profissionais;
create trigger caixa_alta_profissionais before insert or update on public.profissionais
  for each row execute function public.caixa_alta_profissionais();

-- Conversão de uma vez dos cadastros que já existem. Os outros gatilhos das tabelas
-- (data de atualização, avisos, histórico) ficam desligados só durante esta conversão,
-- para ela não gerar notificação nem marcar 600 cadastros como "editados agora".
alter table public.instituicoes disable trigger user;
update public.instituicoes
   set nome = upper(btrim(nome)), razao_social = upper(btrim(razao_social)),
       logradouro = upper(btrim(logradouro)), bairro = upper(btrim(bairro)), cidade = upper(btrim(cidade))
 where nome is distinct from upper(btrim(nome)) or razao_social is distinct from upper(btrim(razao_social))
    or logradouro is distinct from upper(btrim(logradouro)) or bairro is distinct from upper(btrim(bairro))
    or cidade is distinct from upper(btrim(cidade));
alter table public.instituicoes enable trigger user;

alter table public.profissionais disable trigger user;
update public.profissionais set nome = upper(btrim(nome)) where nome is distinct from upper(btrim(nome));
alter table public.profissionais enable trigger user;

-- 2) Itens padronizados: preço pago por cada instituição ------------------------
alter table public.itens_padronizados add column if not exists preco numeric(12,2);
alter table public.itens_padronizados drop constraint if exists itens_padronizados_preco_chk;
alter table public.itens_padronizados add constraint itens_padronizados_preco_chk check (preco is null or preco >= 0);

-- 3) Sell out: assessor (nutricionista) passa a ver o faturamento de todas as empresas
--    (decisão da gerência em 03/12/2026). Atendente continua sem acesso.
create or replace function public.faturamento_chave()
returns text language plpgsql stable security definer
set search_path = public as $fn$
begin
  if not (coalesce(app_eh_admin(), false)
          or exists (select 1 from usuarios u where u.id = app_usuario_id()
                       and u.perfil = 'nutricionista' and u.status = 'ativo'
                       and not coalesce(u.arquivado, false))) then
    return null;
  end if;
  return (select valor from app_segredos where nome = 'faturamento_chave');
end $fn$;
revoke all on function public.faturamento_chave() from public;
grant execute on function public.faturamento_chave() to anon, authenticated;

-- 4) Portfólio de produtos -----------------------------------------------------
--    Todos os logados veem (inclusive o atendimento). Admin e assessores cadastram
--    e editam. Só admin exclui.
create table if not exists public.portfolio_produtos (
  id             uuid primary key default gen_random_uuid(),
  nome           text not null,
  marca          text,
  categoria      text,
  apresentacao   text,
  codigo         text,
  descricao      text,
  indicacoes     text,
  ficha_tecnica  text,
  modo_uso       text,
  contraindicacoes text,
  palavras_chave text,
  foto_path      text,
  ficha_path     text,
  ficha_nome     text,
  ativo          boolean not null default true,
  criado_por     uuid,
  criado_em      timestamptz not null default now(),
  atualizado_por uuid,
  atualizado_em  timestamptz not null default now(),
  constraint portfolio_nome_chk check (length(btrim(nome)) between 1 and 160)
);
create table if not exists public.portfolio_trocas (
  id            uuid primary key default gen_random_uuid(),
  produto_id    uuid not null references public.portfolio_produtos(id) on delete cascade,
  substituto_id uuid not null references public.portfolio_produtos(id) on delete cascade,
  observacao    text,
  criado_por    uuid,
  criado_em     timestamptz not null default now(),
  constraint portfolio_troca_diferente check (produto_id <> substituto_id),
  constraint portfolio_troca_unica unique (produto_id, substituto_id)
);

create or replace function public.app_pode_portfolio()
returns boolean language sql stable security definer set search_path = public as $fn$
  select coalesce(public.app_eh_admin(), false)
      or exists (select 1 from usuarios u where u.id = public.app_usuario_id()
                   and u.perfil = 'nutricionista' and u.status = 'ativo');
$fn$;
revoke all on function public.app_pode_portfolio() from public;
grant execute on function public.app_pode_portfolio() to anon, authenticated;

create or replace function public.portfolio_carimbo()
returns trigger language plpgsql as $fn$
begin
  if tg_op = 'INSERT' then new.criado_por := public.app_usuario_id(); new.criado_em := now();
  else new.criado_por := old.criado_por; new.criado_em := old.criado_em; end if;
  new.atualizado_por := public.app_usuario_id(); new.atualizado_em := now();
  return new;
end $fn$;
drop trigger if exists portfolio_carimbo on public.portfolio_produtos;
create trigger portfolio_carimbo before insert or update on public.portfolio_produtos
  for each row execute function public.portfolio_carimbo();

alter table public.portfolio_produtos enable row level security;
alter table public.portfolio_trocas enable row level security;
drop policy if exists portfolio_ver on public.portfolio_produtos;
create policy portfolio_ver on public.portfolio_produtos for select using (coalesce(public.app_identificado(), false));
drop policy if exists portfolio_criar on public.portfolio_produtos;
create policy portfolio_criar on public.portfolio_produtos for insert with check (public.app_pode_portfolio());
drop policy if exists portfolio_editar on public.portfolio_produtos;
create policy portfolio_editar on public.portfolio_produtos for update using (public.app_pode_portfolio()) with check (public.app_pode_portfolio());
drop policy if exists portfolio_apagar on public.portfolio_produtos;
create policy portfolio_apagar on public.portfolio_produtos for delete using (coalesce(public.app_eh_admin(), false));
drop policy if exists portfolio_trocas_ver on public.portfolio_trocas;
create policy portfolio_trocas_ver on public.portfolio_trocas for select using (coalesce(public.app_identificado(), false));
drop policy if exists portfolio_trocas_criar on public.portfolio_trocas;
create policy portfolio_trocas_criar on public.portfolio_trocas for insert with check (public.app_pode_portfolio());
drop policy if exists portfolio_trocas_apagar on public.portfolio_trocas;
create policy portfolio_trocas_apagar on public.portfolio_trocas for delete using (public.app_pode_portfolio());
revoke all on public.portfolio_produtos from anon, authenticated;
grant select, insert, update, delete on public.portfolio_produtos to anon, authenticated;
revoke all on public.portfolio_trocas from anon, authenticated;
grant select, insert, delete on public.portfolio_trocas to anon, authenticated;

-- Fotos e fichas técnicas (PDF) dos produtos. Não é dado sigiloso: leitura pública
-- por link (para a foto abrir rápido); só admin e assessores enviam ou apagam.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('portfolio', 'portfolio', true, 10485760, array['image/jpeg', 'image/png', 'image/webp', 'application/pdf'])
on conflict (id) do update set public = true, file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;
drop policy if exists portfolio_arq_ver on storage.objects;
create policy portfolio_arq_ver on storage.objects for select
  using (bucket_id = 'portfolio' and coalesce(public.app_identificado(), false));
drop policy if exists portfolio_arq_enviar on storage.objects;
create policy portfolio_arq_enviar on storage.objects for insert
  with check (bucket_id = 'portfolio' and public.app_pode_portfolio());
drop policy if exists portfolio_arq_apagar on storage.objects;
create policy portfolio_arq_apagar on storage.objects for delete
  using (bucket_id = 'portfolio' and public.app_pode_portfolio());

commit;

select 'aplicado' as ok,
       (select count(*) from public.backup_nomes_caixa_alta) as nomes_guardados;
