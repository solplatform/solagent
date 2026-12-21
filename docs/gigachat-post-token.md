# Получить токен доступа

[source](https://developers.sber.ru/docs/ru/gigachat/api/reference/rest/post-token.md)


## Адрес запроса

**POST** `https://ngw.devices.sberbank.ru:9443/api/v2/oauth`


## Описание

Возвращает токен доступа для авторизации запросов к API.
Токен доступа действителен в течение 30 минут.
Запросы на получение токена можно отправлять до 10 раз в секунду.

В заголовке `Authorization` нужно передать ключ авторизации, полученный при создании проекта GigaChat API в личном кабинете.
Как получить ключ авторизации читайте в разделах [Быстрый старт для физических лиц](/ru/gigachat/quickstart/ind-using-api) и [Быстрый старт для ИП и юридических лиц](/ru/gigachat/quickstart/legal-using-api).

<details>
  <summary>Подробнее о ключе авторизации</summary>

  Ключ авторизации (англ. *Authorization key*) нужен для получения токена доступа Access token, с помощью которого авторизуются запросы к GigaChat API.

  Авторизационный ключ — строка, полученная в результате кодирования в Base64 клиентского идентификатора (Client ID) и ключа (Client Secret) API.
  Вы можете использовать готовый ключ из личного кабинета или самостоятельно закодировать Client ID и Client Secret.
</details>

<ParamsDetails parameters={[{"name":"RqUID","in":"header","description":"Уникальный идентификатор запроса. Соответствует формату [`uuid4`](https://www.uuidgenerator.net/version4).\n\nПараметр для журналирования входящих вызовов и разбора инцидентов.\nИдентификатор нужно указать самостоятельно, для этого можно использовать стандартные библиотеки и классы для генерации UUID и GUID.\n\nПример: `6f0b1291-c7f3-43c6-bb2e-9f3efb2dc98e`.\n","required":true,"schema":{"type":"string","format":"UUIDv4","example":"6f0b1291-c7f3-43c6-bb2e-9f3efb2dc98e"}}]} />

<RequestSchema title={"Body"} body={{"content":{"application/x-www-form-urlencoded":{"schema":{"type":"object","properties":{"scope":{"description":"Версия API. Возможные значения:\n\n  * `GIGACHAT_API_PERS` — доступ для физических лиц.\n  * `GIGACHAT_API_B2B` — доступ для ИП и юридических лиц по [платным пакетам](/ru/gigachat/legal-quickstart).\n  * `GIGACHAT_API_CORP` — доступ для ИП и юридических лиц по схеме [pay-as-you-go](/ru/gigachat/legal-quickstart).\n","type":"string","enum":["GIGACHAT_API_PERS","GIGACHAT_API_B2B","GIGACHAT_API_CORP"],"example":"GIGACHAT_API_PERS"}},"required":["scope"]}}}}} />

<StatusCodes id={undefined} label={undefined} responses={{"200":{"content":{"application/json":{"schema":{"type":"object","properties":{"access_token":{"type":"string","description":"Токен для авторизации запросов.","example":"eyJhbGci3iJkaXIiLCJlbmMiOiJBMTI4R0NNIiwidHlwIjoiSldUIn0..Dx7iF7cCxL8SSTKx.Uu9bPK3tPe_crdhOJqU3fmgJo_Ffvt4UsbTG6Nn0CHghuZgA4mD9qiUiSVC--okoGFkjO77W.vjYrk3T7vGM6SoxytPkDJw\n"},"expires_at":{"format":"unix timestamp в миллисекундах","description":"Дата и время истечения действия токена в миллисекундах, в формате unix timestamp.","type":"integer","example":1739784663483}},"title":"Token"}}},"description":"OK"},"400":{"description":"400 Bad request.\n\nНекорректный формат запроса.\n"},"401":{"description":"Ошибка авторизации.","content":{"application/json":{"schema":{"type":"object","properties":{"code":{"type":"integer","description":"Код ошибки.","example":6},"message":{"type":"string","description":"Описание ошибки.","example":"credentials doesn't match db data"}}}}}}}} />