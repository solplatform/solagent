# Список моделей

[source](https://developers.sber.ru/docs/ru/gigachat/api/reference/rest/get-models.md)


## Адрес запроса

**GET** `https://api.giga.chat/v1/models`


## Описание

Возвращает массив объектов с данными доступных моделей.
Описание доступных моделей в разделе [Модели GigaChat](/ru/gigachat/models/main).

:::note

Модель GigaChat-3-Ultra доступна только физическим лицам в рамках [freemium-режима](/ru/gigachat/tariffs/individual-tariffs).
Подробнее — в разделе [Выбор модели для генерации](/ru/gigachat/guides/selecting-a-model).

:::

<ParamsDetails parameters={[{"name":"X-Client-ID","in":"header","description":"Произвольный идентификатор пользователя.\nИспользуется для логирования и [ограничения доступа к файлам](/ru/gigachat/guides/working-with-files#dostup-k-failam).\n\nЕсли вы передали этот заголовок при запросе на создание изображения, то для скачивания изображения в запросе <APIMethod type=\"GET\" path=\"/files/{file_id}/content\" link=\"/ru/gigachat/api/reference/rest/get-file-id\"></APIMethod> нужно передать этот же заголовок.\n","schema":{"type":"string"}},{"in":"header","name":"X-Request-ID","description":"Произвольный идентификатор запроса, который используется для логирования.\nЕсли не передан явно, GigaChat API автоматически сгенерирует идентификатор в формате UUIDv4.\n","schema":{"type":"string","example":"my-request-id-1"}},{"in":"header","name":"X-Session-ID","description":"Произвольный идентификатор сессии, который используется для логирования.\nЕсли не передан явно, GigaChat API автоматически сгенерирует идентификатор в формате UUIDv4.\n","schema":{"type":"string","example":"my-session-id-1"}},{"in":"header","name":"User-Agent","description":"Произвольный идентификатор клиента.\nНаличие заголовка поможет избежать ошибки авторизации.\n","schema":{"type":"string","example":"MyApplication"}}]} />

<RequestSchema title={"Body"} body={undefined} />

<StatusCodes id={undefined} label={undefined} responses={{"200":{"content":{"application/json":{"schema":{"type":"object","properties":{"data":{"type":"array","items":{"type":"object","properties":{"id":{"description":"Название модели. Описание доступных моделей смотрите в разделе [Модели GigaChat](/ru/gigachat/models/main).\n\nМодели в раннем доступе отмечены постфиксом `-preview`.\nНапример, `GigaChat-Pro-preview`.\n","type":"string","example":"GigaChat:2.0.28.2"},"object":{"description":"Тип сущности в ответе, например, модель.","type":"string","example":"model"},"owned_by":{"description":"Владелец модели.","type":"string","example":"salutedevices"},"type":{"description":"Тип модели.\nВозможные значения:\n\n* `chat` — модель для генерации;\n* `aicheck` — модель для проверки, [создан ли текст с помощью ИИ](/ru/gigachat/api/reference/rest/post-ai-check);\n* `embedder` — модель для создания [эмбеддингов](/ru/gigachat/api/reference/rest/post-embeddings).\n","enum":["chat","aicheck","embedder"]}},"title":"Model"}},"object":{"description":"Тип сущности в ответе, например, список.","type":"string","example":"list"}},"title":"Models"}}},"description":"OK"},"401":{"description":"Ошибка авторизации.","content":{"application/json":{"schema":{"type":"object","properties":{"status":{"type":"integer","description":"HTTP-код сообщения.","default":401},"message":{"type":"string","description":"Описание ошибки.","default":"Unauthorized"}}}}}}}} />