# Фронтенд-фреймворки и React Native

Краткие правила по React, Vue, Svelte и React Native. Узкие темы не дублируются: дисциплину хуков React смотри в навыке `react-hooks-discipline`, Vue 3 Composition API — в `vue3-composition`, серверный NestJS — в `nestjs`. Версии и API сверяй с официальной документацией фреймворка.

## Шаг 1. Определи стек и версии

Проверь `package.json`: `react` и `react-dom`, `vue`, `nuxt`, `svelte`, `@sveltejs/kit`, `react-native`, `expo`, `next`, `@angular/core`. Версия определяет доступные API: хуки React 19, руны Svelte 5, Composition API Vue 3. Не применяй идиомы одной версии в проекте на другой.

## React

- Только функциональные компоненты и хуки. Правила хуков, зависимости эффектов и собственные хуки — в навыке `react-hooks-discipline`.
- Состояние: локальное `useState`/`useReducer`; подъём состояния, когда оно нужно нескольким компонентам; контекст — для редко меняющихся значений (тема, локаль, пользователь); внешнее хранилище (Zustand, Redux Toolkit, Jotai) — когда состояние действительно глобальное и сложное.
- Не дублируй производное состояние в `useState`: вычисляй его при рендере или через `useMemo` по замерам. Не синхронизируй состояния эффектами.
- `useEffect` — только для синхронизации с внешним миром (подписки, запросы, работа с DOM). Запросы данных в приложении лучше выполняй в загрузчиках маршрута или в библиотеке кэширования (TanStack Query, SWR).
- `key` в списках — стабильный идентификатор, а не индекс.
- Мемоизация (`memo`, `useMemo`, `useCallback`) — по результатам профилирования. Если в проекте включён React Compiler, сверься с его настройками и не добавляй мемоизацию вслепую.
- Разделение кода: `React.lazy(() => import("./Page"))` вместе с `Suspense` и `fallback`. Ошибки рендера лови границей ошибок (`react-error-boundary` или собственный компонент с `getDerivedStateFromError`).
- Формы: контролируемые поля, валидация на клиенте и обязательно на сервере. Для сложных форм — `react-hook-form` с `zod`-схемой.
- React 19: Actions и хуки `useActionState`, `useFormStatus`, `useOptimistic`; `use()` читает промис или контекст и может вызываться условно. Используй их в формах и при потоковой загрузке данных, если версия React это позволяет.
- Серверные компоненты (React Server Components) выполняются на сервере и не попадают в клиентский бандл. Директиву `"use client"` ставь на границе клиентского поддерева, а `"use server"` — на серверных действиях. Не передавай секреты и лишние данные в пропсы клиентских компонентов. Потоковую отдачу оформляй через `Suspense` вокруг медленных частей.
- В `StrictMode` эффекты в разработке вызываются дважды — эффект должен быть идемпотентным и корректно отменяться.
- В Next.js и других мета-фреймворках серверные компоненты включены по умолчанию (App Router). Переменные с префиксом `NEXT_PUBLIC_` попадают в клиентский бандл — секретов там быть не должно.

## Vue

- Используй Composition API с `<script setup lang="ts">`: `ref`, `reactive`, `computed`, `watch`, `defineProps`, `defineEmits`, `defineModel`.
- Типизируй пропсы и события через дженерики `defineProps<Props>()` и `defineEmits<{ submit: [payload: Form] }>()`.
- Детали: границы компонентов, композаблы, `provide`/`inject`, `v-model` — в навыке `vue3-composition`.
- Глобальное состояние — Pinia; маршруты — Vue Router с ленивой загрузкой компонентов (`() => import("./Page.vue")`).
- В Nuxt: `useFetch`/`useAsyncData` для данных с SSR, `server/api` для серверных эндпоинтов, `runtimeConfig` для настроек. Секреты храни только в приватной части `runtimeConfig` и серверных переменных; всё, что в `public`, уходит в клиент.
- Не используй `v-html` с пользовательскими данными — это XSS (см. [аудит безопасности](security-audit.md)).

## Svelte

- В Svelte 5 используй руны: `$state`, `$derived`, `$effect`, `$props`, `$bindable`. События записываются как атрибуты (`onclick={handler}`), а не через `on:click`.
- Повторяющиеся фрагменты разметки — сниппеты `{#snippet name()}...{/snippet}` и `{@render name()}`.
- `$effect` — для синхронизации с внешним миром, а не для вычисления производных значений: для них есть `$derived`.
- `{@html}` вставляет разметку без экранирования — допустим только для санитизированного содержимого.
- В SvelteKit: маршрутизация по файлам в `src/routes` (`+page.svelte`, `+layout.svelte`, `+page.ts` для универсального `load`, `+page.server.ts` для серверного `load` и действий форм, `+server.ts` для API-эндпоинтов). Серверные хуки — `src/hooks.server.ts`.
- Переменные окружения: `$env/static/private` и `$env/dynamic/private` только на сервере, `$env/static/public` и `$env/dynamic/public` — на клиенте. Не импортируй приватные модули в клиентский код.
- Адаптер сборки (`@sveltejs/adapter-node`, `adapter-static`, `adapter-auto`) должен соответствовать среде развёртывания.

## React Native

- Сборщик — Metro (`metro.config.js`); команды: `npx react-native start`, `npx react-native run-android`, `npx react-native run-ios`. Для Expo: `npx expo start`, `npx expo prebuild`, сборка через EAS Build.
- Навигация: React Navigation (стек, табы, глубокие ссылки) или Expo Router с маршрутизацией по файлам в `app/`. Экран получает типизированные параметры.
- Платформенные различия:
    - `Platform.OS` и `Platform.select({ ios: ..., android: ... })`;
    - платформенные файлы `Button.ios.tsx` и `Button.android.tsx`, общий вариант `Button.native.tsx`;
    - отступы под вырезы и системные панели — `react-native-safe-area-context`, а не только `SafeAreaView`;
    - различия навигации, клавиатуры, разрешений и жестов проверяй на обеих платформах.
- Списки: `FlatList` с `keyExtractor`, `getItemLayout`, мемоизированной строкой; для больших списков — `FlashList` или виртуализация.
- Анимации: `Animated` с `useNativeDriver: true` или `react-native-reanimated`; тяжёлую работу не выполняй в JS-потоке.
- Новая архитектура (Fabric и TurboModules) включена по умолчанию в новых версиях React Native; проверь `newArchEnabled` и совместимость нативных библиотек.
- Сборка iOS: зависимости CocoaPods (`bundle exec pod install` в `ios/`), идентификатор `bundleIdentifier`, разрешения в `Info.plist` с понятными причинами. Сборка Android: Gradle, `applicationId` в `android/app/build.gradle`, разрешения в `AndroidManifest.xml`, подпись релиза.
- Безопасность: JS-бандл извлекается из приложения, поэтому API-ключи и секреты в нём хранить нельзя — выноси их на сервер. Токены сессии — в `expo-secure-store` или `react-native-keychain`. Убери отладочные логи из релизной сборки, включи минификацию и обфускацию (R8/ProGuard на Android, Hermes bytecode).
- Отладка: React Native DevTools, `__DEV__`, логи нативного слоя (Logcat, Xcode Console).

## Мета-фреймворки и NestJS

- Next.js, Nuxt, SvelteKit и Astro определяют сборку, маршрутизацию и серверный рендеринг. Следуй их соглашениям и не добавляй поверх них лишний слой состояния или сборки.
- В любом мета-фреймворке проверяй, какие переменные окружения публичны (`NEXT_PUBLIC_*`, `NUXT_PUBLIC_*`, `PUBLIC_*`, `$env/static/public`), и не клади туда секреты.
- Серверные приложения на NestJS — отдельный навык `nestjs`: модули, провайдеры, конвейер запроса, валидация DTO, аутентификация.

## Чек-лист

- [ ] Версии фреймворка и мета-фреймворка учтены, API соответствуют версии.
- [ ] Состояние размещено по необходимости, производные значения не дублируются в состоянии.
- [ ] Нет пользовательских данных в `dangerouslySetInnerHTML`, `v-html` и `{@html}` без санитизации.
- [ ] Секреты не попадают в клиентский бандл и мобильное приложение.
- [ ] Серверные и клиентские границы в React Server Components, Nuxt и SvelteKit соблюдены.
- [ ] В React Native проверены обе платформы, разрешения и безопасное хранение токенов.
