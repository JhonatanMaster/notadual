-- Prova de que a auditoria da plataforma recusa insercao fora de read committed.
--
-- O nivel de isolamento so pode ser trocado antes da primeira consulta da transacao, entao este teste
-- fica num arquivo proprio, que comeca pelo set transaction e precisa rodar numa transacao so, como o
-- script de schema faz com psql e single transaction. Dentro do bloco do 0005 a troca ja nao e possivel.
-- Se a insercao fosse aceita, a excecao do caso desfaria a linha junto com a transacao, entao nada de
-- teste fica no banco em nenhum dos dois casos.

set transaction isolation level repeatable read;

do $$
begin
  if pg_catalog.current_setting('transaction_isolation') <> 'repeatable read' then
    raise exception 'Preparo do teste: a transacao nao esta em repeatable read, rode o arquivo numa transacao so';
  end if;

  execute 'set local role notadual_plataforma';

  begin
    insert into plataforma.auditoria (ator_tipo, acao)
      values ('sistema', 'aviso_enviado');
    raise exception 'Caso insercao na auditoria em repeatable read: insert aceito';
  exception when object_not_in_prerequisite_state then
    null;
  end;

  raise notice 'Auditoria em repeatable read OK';
end
$$;
