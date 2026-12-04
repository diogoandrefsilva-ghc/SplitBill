-- =====================================================================
-- SplitBill — Migração: a quem foi DADA a gamebox.
-- Correr no SQL Editor do Supabase (projeto do SplitBill).
-- É IDEMPOTENTE: pode ser corrida mais que uma vez sem erro.
-- Depende de db/gamebox.sql (eventos.gamebox) e de db/vai-jogo.sql.
--
-- O PROBLEMA QUE RESOLVE:
-- quem não vai ao jogo diz "Gamebox disponível? Sim" e o grupo é avisado de
-- que há lugar. Mas depois de a box ir para alguém, a app continuava a
-- anunciá-la como livre — e quem andava à procura não sabia se ainda valia a
-- pena perguntar. Agora quem a deu diz A QUEM: um dos amigos ou outra pessoa
-- qualquer (um nome escrito à mão). Dada, deixa de contar como box livre.
--
-- FORMATO: jsonb {"Dono": "Quem a recebeu"}. O dono é um nome de amigo (o da
-- conta que responde); quem a recebeu é texto livre, até 40 caracteres — pode
-- ser um amigo ou alguém de fora do grupo.
-- Só conta enquanto a box estiver disponível (eventos.gamebox ->> dono =
-- 'true') e o dono não for ao jogo: a app apaga esta resposta quando a box
-- deixa de estar disponível, e não lhe liga se ficar alguma para trás.
--
-- O nome de quem recebeu é TEXTO ESCOLHIDO PELO UTILIZADOR: a app escapa-o
-- sempre ao desenhar, e não vai para notificação nenhuma.
--
-- Sem esta migração a app funciona à mesma: `GAMEBOX_PARA_COL` fica false, a
-- pergunta "A quem a deste?" não aparece e a box disponível conta como livre,
-- como sempre contou.
-- =====================================================================

ALTER TABLE splitbill.eventos
  ADD COLUMN IF NOT EXISTS gamebox_para jsonb;

COMMENT ON COLUMN splitbill.eventos.gamebox_para IS
  'A quem foi dada a gamebox de cada um: {"Dono": "Quem a recebeu"} (texto '
  'livre, até 40 caracteres). Só conta enquanto eventos.gamebox ->> dono for '
  'true e o dono não for ao jogo. Dada = deixa de contar como box livre.';

-- ── marcar_gamebox_para(evento, para) ────────────────────────────────
-- Irmã da splitbill.marcar_gamebox (db/gamebox.sql): escreve só as chaves dos
-- nomes desta conta em `eventos.gamebox_para`. SECURITY DEFINER pela mesma
-- razão — dar UPDATE em `eventos` a um convocado deixava-o mexer no resto da
-- linha (fatura, pagador, substituto).
--   p_para = 'Nome'  dei a minha box a esta pessoa (a box tem de estar
--                    disponível: só se dá o que se disponibilizou)
--   p_para = NULL    apaga a resposta (ainda está livre / deixou de estar
--                    disponível)
CREATE OR REPLACE FUNCTION splitbill.marcar_gamebox_para(p_evento_id bigint, p_para text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = splitbill, public
AS $$
DECLARE
  v_email  text := lower(coalesce(auth.jwt() ->> 'email', ''));
  v_nomes  text[];
  v_atual  jsonb;
  v_box    jsonb;
  v_jogo   jsonb;
  v_nova   jsonb;
  v_nome   text;
  v_para   text := nullif(btrim(coalesce(p_para, '')), '');
BEGIN
  IF NOT splitbill.is_allowed() THEN
    RAISE EXCEPTION 'conta sem acesso a esta app';
  END IF;

  -- O nome é texto livre: curto e sem caracteres de controlo.
  IF v_para IS NOT NULL AND (char_length(v_para) > 40 OR v_para ~ '[[:cntrl:]]') THEN
    RAISE EXCEPTION 'nome inválido (até 40 caracteres)';
  END IF;

  SELECT array_agg(au.amigo) INTO v_nomes
    FROM splitbill.amigo_users au
   WHERE lower(au.email) = v_email;
  IF v_nomes IS NULL OR array_length(v_nomes, 1) = 0 THEN
    RAISE EXCEPTION 'a tua conta ainda não está associada a nenhum nome';
  END IF;

  -- Só eventos por fechar: a box de um evento fechado é história.
  SELECT coalesce(e.gamebox_para, '{}'::jsonb), coalesce(e.gamebox, '{}'::jsonb),
         coalesce(e.vai_jogo, '{}'::jsonb)
    INTO v_atual, v_box, v_jogo
    FROM splitbill.eventos e
   WHERE e.id = p_evento_id
     AND e.total_fatura IS NULL;
  IF v_atual IS NULL THEN
    RAISE EXCEPTION 'evento inexistente ou já fechado';
  END IF;

  IF v_para IS NOT NULL AND v_para = ANY (v_nomes) THEN
    RAISE EXCEPTION 'a box já é tua';
  END IF;

  v_nova := v_atual;
  FOREACH v_nome IN ARRAY v_nomes LOOP
    IF v_para IS NULL THEN
      v_nova := v_nova - v_nome;
    ELSE
      -- As regras da box, outra vez do lado do servidor: só se dá a box que
      -- se disponibilizou, e quem vai ao jogo ocupa a própria.
      IF coalesce((v_box ->> v_nome) = 'true', false) = false THEN
        RAISE EXCEPTION 'disponibiliza primeiro a box';
      END IF;
      IF coalesce((v_jogo ->> v_nome) = 'true', false) THEN
        RAISE EXCEPTION 'quem vai ao jogo não pode dar a gamebox';
      END IF;
      v_nova := jsonb_set(v_nova, ARRAY[v_nome], to_jsonb(v_para), true);
    END IF;
  END LOOP;

  UPDATE splitbill.eventos SET gamebox_para = v_nova WHERE id = p_evento_id;
  RETURN v_nova;
END;
$$;

REVOKE ALL ON FUNCTION splitbill.marcar_gamebox_para(bigint, text) FROM public;
GRANT EXECUTE ON FUNCTION splitbill.marcar_gamebox_para(bigint, text) TO authenticated;

COMMENT ON FUNCTION splitbill.marcar_gamebox_para(bigint, text) IS
  'Diz a quem a conta autenticada deu a gamebox neste evento (texto livre, até '
  '40 caracteres), ou apaga a resposta com NULL, em eventos.gamebox_para. '
  'Recusa se a box não estiver disponível ou se o dono vai ao jogo. SECURITY '
  'DEFINER pela mesma razão da marcar_gamebox.';

-- Nota: NÃO é preciso mexer nas políticas de `eventos` — RLS é por linha, não
-- por coluna, e o admin/substituto gravam esta coluna no PATCH normal.
-- =====================================================================
