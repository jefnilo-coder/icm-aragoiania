# Aplicativo ICM Aragoiânia

Aplicação web responsiva para cadastro de membros, grupos, escalas, frequência, ocorrências, assistência e ações ministeriais. A interface é publicada como site estático no GitHub Pages. Autenticação, banco de dados e anexos privados ficam no Supabase.

## Estado inicial

O código não contém a listagem real de membros nem dados de ocorrências. A listagem fornecida em PDF informa 74 pessoas, mas é uma digitalização; cadastros devem ser conferidos pela liderança antes do uso. Não coloque relatórios de membros, fotos, vídeos, chaves secretas ou dados pessoais neste repositório.

## Configuração do Supabase

1. Crie um projeto Supabase e mantenha o acesso ao painel com a administração da igreja.
2. No **SQL Editor**, execute `supabase/schema.sql` uma vez. O script configura tabelas, funções de autorização, políticas Row Level Security e um bucket privado para mídia.
3. Em **Authentication > Providers > Email**, mantenha o cadastro público desabilitado. Crie contas pelo painel de administração.
4. Depois de criar cada conta, cadastre o perfil correspondente pelo SQL Editor. Para o primeiro administrador:

   ```sql
   insert into public.profiles(id, full_name, role)
   values ('UUID-DO-USUARIO-AUTH', 'Nome do administrador', 'administrator');
   ```

5. Para os responsáveis de assistência, informe o grupo:

   ```sql
   insert into public.profiles(id, full_name, role, assistance_group_id)
   values ('UUID-DO-USUARIO-AUTH', 'Nome do responsável', 'assistance_manager',
           (select id from public.assistance_groups where name='Grupo A'));
   ```

   Funções válidas: `administrator`, `pastor`, `deacon`, `assistance_manager`, `group_manager` e `member`. Responsáveis de grupo usam `church_group_id`; localize o grupo pelo nome.

6. Copie a **Project URL** e a chave pública **publishable/anon** para `config.js`. Nunca use `service_role` ou uma chave secreta no site.
7. Cadastre as pessoas e confirme grupos e funções com a liderança antes dos lançamentos operacionais.

## Atualização de visitantes e funções

Para uma instalação existente, execute `supabase/migration_visitante_assistido.sql` no SQL Editor do Supabase antes de publicar a versão atualizada. O cadastro passa a permitir associar visitantes a um membro que os acompanha; esse vínculo aparece na lista de membros e respeita as permissões de assistência já configuradas. O sexo da pessoa também é armazenado e aparece no relatório. As funções importadas são armazenadas separadamente e aparecem junto aos grupos.

## Publicação no GitHub Pages

1. Crie um repositório GitHub novo para o app, por exemplo `icm-aragoiania`. O repositório deve conter apenas código e configuração pública. O site publicado pode ser acessado por qualquer pessoa, embora os dados exijam login.
2. Envie o conteúdo desta pasta para a raiz da branch `main`.
3. Em **Settings > Pages**, escolha **Deploy from a branch**, branch `main` e pasta `/ (root)`.
4. Aguarde a publicação e abra a URL indicada em **Settings > Pages**.

GitHub Pages não executa o banco nem autentica usuários. O Supabase aplica as permissões em cada consulta, inclusive aos anexos privados.

## Perfis e proteção de dados

- Todos os perfis autenticados podem registrar ocorrências. Somente administrador, pastor e diáconos podem ler, analisar e atualizar ocorrências.
- Responsáveis dos grupos A e B consultam e gerenciam apenas o grupo de assistência associado ao perfil.
- Responsáveis dos grupos da igreja ficam limitados ao grupo associado ao perfil.
- Fotos e vídeos usam um bucket privado.
- O limite de frequência é 40%; percentuais inferiores aparecem em vermelho.
- Sexta-feira é bloqueada para culto regular; eventos extraordinários são identificados como tais.


