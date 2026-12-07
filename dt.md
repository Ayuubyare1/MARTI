# Hagaha Beddelka Project-iga Marti: Firebase / Firestore -> Supabase

Dukumeentigan wuxuu sharraxayaa tallaabooyinka dhammaystiran ee aad **Marti App** uga wareejinayso **Firebase Auth & Cloud Firestore** una wareejinayso **Supabase (Auth + PostgreSQL + Realtime)**, iyadoo lagu saleeyay faylasha dhabta ah ee hadda ku jira project-igaaga.

---

## Guudmar: Waxyaabaha Hadda Ku Xiran Firebase

Project-iga hadda wuxuu isticmaalaa:
- **Packages (`pubspec.yaml`)**: `firebase_core`, `firebase_auth`, `cloud_firestore`
- **Android Config**: `android/app/google-services.json`, `android/app/build.gradle.kts`, `android/build.gradle.kts`
- **4 Collections (Firestore)**:
  1. `users` (profile-ka isticmaalaha + `hoopayBalance`)
  2. `events` (xafladaha, koodhadhka `vipCode`/`regularCode`/`privateCode`, tirada martida, dakhliga)
  3. `requests` (codsiyada ku biirista, `personalReferralCode`, `isScanned`, lacag-bixinta)
  4. `notifications` (ogeysiisyada)
- **16 Fayl oo ku jira `lib/`**:
  - `lib/main.dart`
  - `lib/services/firebase_service.dart`
  - `lib/auth/login_screen.dart`
  - `lib/auth/signup_screen.dart`
  - `lib/auth/forgot_password_screen.dart`
  - `lib/screens/home_screen.dart`
  - `lib/screens/marti_screen.dart`
  - `lib/screens/create_invitation_sheet.dart`
  - `lib/screens/join_event_sheet.dart`
  - `lib/screens/event_detail_sheet.dart`
  - `lib/screens/guests_sheet.dart`
  - `lib/screens/global_requests_sheet.dart`
  - `lib/screens/my_reinvited_sheet.dart`
  - `lib/screens/notifications_screen.dart`
  - `lib/screens/profile_screen.dart`
  - `lib/screens/scanner_screen.dart`

---

## Tallaabada 1: Samee Supabase Project

1. Gal [supabase.com](https://supabase.com) oo samee project cusub (tusaale: `marti`).
2. Ka soo qaado **Project Settings -> API**:
   - `Project URL` (tusaale: `https://xxxxx.supabase.co`)
   - `anon public key`
3. Haddii aad rabto in signup-ku isla markiiba shaqeeyo sida Firebase (email xaqiijin la'aan marka la tijaabinayo):
   - Tag **Authentication -> Providers -> Email** oo dami **Confirm email** (ama ha furnaado haddii aad rabto xaqiijinta email-ka).

---

## Tallaabada 2: Dhis Tables-ka PostgreSQL & SQL Functions

Tag **SQL Editor** gudaha Supabase Dashboard oo ku orod SQL-kan hoose. Waxay dhisaysaa dhammaan 4-ta tables ee u dhigma Firestore collections-kaaga, iyo RPC functions-ka beddelaya `FieldValue.increment` iyo `FieldValue.arrayUnion`/`arrayRemove`.

```sql
-- 1. USERS (Profile + HooPay Wallet)
create table public.users (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '',
  username text unique not null,
  email text not null default '',
  phone_number text not null default '',
  profile_picture_url text not null default '',
  hoopay_balance numeric not null default 200.0,
  created_at timestamptz not null default now(),
  updated_at timestamptz
);

-- 2. EVENTS
create table public.events (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  type text not null default 'Other',
  date text not null,
  time text not null,
  location text not null default '',
  description text not null default '',
  status text not null default 'Upcoming', -- 'Upcoming', 'Active', 'Paused'
  requires_approval boolean not null default false,
  allow_referral boolean not null default false,
  referral_limit integer not null default 0,
  vip_enabled boolean not null default false,
  regular_enabled boolean not null default false,
  private_enabled boolean not null default false,
  has_guest_limit boolean not null default false,
  guest_limit_type text not null default 'overall',
  max_guests integer,
  vip_limit integer,
  regular_limit integer,
  private_limit integer,
  vip_guests_count integer not null default 0,
  regular_guests_count integer not null default 0,
  private_guests_count integer not null default 0,
  guests integer not null default 0,
  is_paid boolean not null default false,
  pricing_type text not null default 'single',
  price text not null default '0',
  general_price text not null default '0',
  vip_price text not null default '0',
  regular_price text not null default '0',
  private_price text not null default '0',
  total_revenue numeric not null default 0,
  withdrawn_amount numeric not null default 0,
  vip_code text not null default '',
  regular_code text not null default '',
  private_code text not null default '',
  creator_id uuid references auth.users(id) on delete cascade,
  creator_email text not null default '',
  creator_name text not null default '',
  attendee_ids uuid[] not null default '{}',
  created_at timestamptz not null default now()
);

-- 3. REQUESTS
create table public.requests (
  id uuid primary key default gen_random_uuid(),
  event_id uuid references public.events(id) on delete cascade,
  event_title text not null default '',
  applicant_id uuid references auth.users(id) on delete set null,
  applicant_display_name text not null default '',
  code_used text not null default '',
  personal_referral_code text not null default '',
  reinvite_limit integer not null default 2,
  reinvited integer not null default 0,
  reinvite_stopped boolean not null default false,
  status text not null default 'Pending', -- 'Pending', 'Accepted', 'Rejected'
  is_paid boolean not null default false,
  ticket_price numeric not null default 0,
  payment_method text not null default 'Free',
  tier_name text not null default '',
  is_scanned boolean not null default false,
  scanned_at timestamptz,
  created_at timestamptz not null default now()
);

-- 4. NOTIFICATIONS
create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_id uuid references auth.users(id) on delete cascade,
  title text not null,
  message text not null,
  type text not null default 'system', -- 'request', 'approval', 'rejection', 'system', 'event'
  event_id uuid,
  event_title text not null default '',
  request_id uuid,
  sender_display_name text not null default '',
  read boolean not null default false,
  created_at timestamptz not null default now()
);
```

### Trigger: Si toos ah u abuur `public.users` marka qof is-diiwaangeliyo

```sql
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer set search_path = public
as $$
begin
  insert into public.users (id, display_name, username, email, phone_number, hoopay_balance)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'display_name', ''),
    coalesce(new.raw_user_meta_data->>'username', 'user_' || left(new.id::text, 8)),
    coalesce(new.email, ''),
    coalesce(new.raw_user_meta_data->>'phone_number', ''),
    200.0
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();
```

### RPC Functions (Beddelka `FieldValue.increment` iyo `arrayUnion`/`arrayRemove`)

```sql
-- 1. Ka jar ama ku dar lacagta HooPay si ammaan ah (Atomic)
create or replace function public.adjust_hoopay_balance(p_user_id uuid, p_delta numeric)
returns boolean
language plpgsql
security definer set search_path = public
as $$
declare
  v_current numeric;
begin
  select hoopay_balance into v_current from public.users where id = p_user_id for update;
  if v_current is null then return false; end if;
  if v_current + p_delta < 0 then return false; end if;

  update public.users
  set hoopay_balance = hoopay_balance + p_delta,
      updated_at = now()
  where id = p_user_id;
  return true;
end;
$$;

-- 2. Ku dar marti xafladda (Join / Accept Request)
create or replace function public.add_event_attendee(
  p_event_id uuid,
  p_user_id uuid,
  p_tier text default '',
  p_revenue_delta numeric default 0
)
returns void
language plpgsql
security definer set search_path = public
as $$
begin
  update public.events
  set
    guests = guests + 1,
    attendee_ids = case
      when not (p_user_id = any(attendee_ids)) then array_append(attendee_ids, p_user_id)
      else attendee_ids
    end,
    vip_guests_count = vip_guests_count + case when p_tier = 'vip' then 1 else 0 end,
    regular_guests_count = regular_guests_count + case when p_tier = 'regular' then 1 else 0 end,
    private_guests_count = private_guests_count + case when p_tier = 'private' then 1 else 0 end,
    total_revenue = total_revenue + p_revenue_delta
  where id = p_event_id;
end;
$$;

-- 3. Ka saar marti xafladda (Leave / Remove Guest)
create or replace function public.remove_event_attendee(
  p_event_id uuid,
  p_user_id uuid
)
returns void
language plpgsql
security definer set search_path = public
as $$
begin
  update public.events
  set
    guests = greatest(0, guests - 1),
    attendee_ids = array_remove(attendee_ids, p_user_id)
  where id = p_event_id;
end;
$$;

-- 4. Kordhi reinvited count ama withdrawn_amount
create or replace function public.increment_reinvited(p_request_id uuid)
returns void
language sql
security definer set search_path = public
as $$
  update public.requests set reinvited = reinvited + 1 where id = p_request_id;
$$;

create or replace function public.record_event_withdrawal(p_event_id uuid, p_amount numeric)
returns void
language sql
security definer set search_path = public
as $$
  update public.events set withdrawn_amount = withdrawn_amount + p_amount where id = p_event_id;
$$;
```

### Row Level Security (RLS) & Realtime

```sql
alter table public.users enable row level security;
alter table public.events enable row level security;
alter table public.requests enable row level security;
alter table public.notifications enable row level security;

-- Users policies
create policy "Users can view all profiles" on public.users
  for select to authenticated using (true);
create policy "Users can update own profile" on public.users
  for update to authenticated using (auth.uid() = id);
create policy "Users can insert own profile" on public.users
  for insert to authenticated with check (auth.uid() = id);

-- Events policies
create policy "Authenticated users can view events" on public.events
  for select to authenticated using (true);
create policy "Users can create events" on public.events
  for insert to authenticated with check (auth.uid() = creator_id);
create policy "Creators can update own events" on public.events
  for update to authenticated using (auth.uid() = creator_id);
create policy "Creators can delete own events" on public.events
  for delete to authenticated using (auth.uid() = creator_id);

-- Requests policies
create policy "Authenticated users can view requests" on public.requests
  for select to authenticated using (true);
create policy "Users can create own requests" on public.requests
  for insert to authenticated with check (auth.uid() = applicant_id);
create policy "Authenticated users can update requests" on public.requests
  for update to authenticated using (true);
create policy "Users or hosts can delete requests" on public.requests
  for delete to authenticated using (true);

-- Notifications policies
create policy "Users can view own notifications" on public.notifications
  for select to authenticated using (auth.uid() = recipient_id);
create policy "Authenticated users can send notifications" on public.notifications
  for insert to authenticated with check (true);
create policy "Users can delete own notifications" on public.notifications
  for delete to authenticated using (auth.uid() = recipient_id);

-- Realtime u fur dhammaan tables-ka
alter publication supabase_realtime add table public.users;
alter publication supabase_realtime add table public.events;
alter publication supabase_realtime add table public.requests;
alter publication supabase_realtime add table public.notifications;
```

> **Fiiro gaar ah:** Haddii aad rabto in amniga sii adkaado mustaqbalka, `requests` update/delete policy-ga waxaa lagu xaddidi karaa `auth.uid() = applicant_id` ama qofka leh `events.creator_id`.

---

## Tallaabada 3: Beddel Dependencies (`pubspec.yaml`) & Android Config

1. **Faylka `pubspec.yaml`**:
   Ka saar:
   ```yaml
   firebase_core: ^3.6.0
   firebase_auth: ^5.3.1
   cloud_firestore: ^5.4.3
   ```
   Ku dar:
   ```yaml
   supabase_flutter: ^2.8.0
   ```
   Kadib orod:
   ```bash
   flutter pub get
   ```

2. **Faylasha Android (ka nadiifi Firebase)**:
   - `android/app/build.gradle.kts`: ka saar `id("com.google.gms.google-services")`
   - `android/build.gradle.kts`: ka saar `classpath("com.google.gms:google-services:4.4.2")`
   - Tirtir faylka `android/app/google-services.json`

---

## Tallaabada 4: Cusboonaysii `lib/main.dart`

Ku beddel `Firebase.initializeApp()` iyo `FirebaseAuth.instance.authStateChanges()`:

```dart
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'welcome_screen.dart';
import 'dashboard.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: 'YOUR_SUPABASE_URL',
    anonKey: 'YOUR_SUPABASE_ANON_KEY',
  );
  runApp(const MyApp());
}
```

Gudaha `AuthWrapper`:
```dart
class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            Supabase.instance.client.auth.currentSession == null) {
          return const Scaffold(
            backgroundColor: Color(0xFF080810),
            body: Center(
              child: CircularProgressIndicator(
                color: Color(0xFF6366F1),
                strokeWidth: 2.5,
              ),
            ),
          );
        }

        final session = snapshot.data?.session ??
            Supabase.instance.client.auth.currentSession;

        if (session != null) {
          return const DashboardScreen();
        }
        return const WelcomeScreen();
      },
    );
  }
}
```

---

## Tallaabada 5: Samee `lib/services/supabase_service.dart` (Beddelka `firebase_service.dart`)

Ku beddel dhammaan shaqooyinka ku jiray `FirebaseService`:

- `currentUser` -> `Supabase.instance.client.auth.currentUser`
- `signUp(...)` -> `client.auth.signUp(email: ..., password: ..., data: {...})` + `client.from('users').upsert(...)`
- `login(...)` -> `client.auth.signInWithPassword(email: ..., password: ...)`
- `logout()` -> `client.auth.signOut()`
- `resetPassword(...)` -> `client.auth.resetPasswordForEmail(email)`
- `getUserProfile()` -> `client.from('users').select().eq('id', uid).maybeSingle()`
- `getHooPayBalance()` -> `client.from('users').select('hoopay_balance').eq('id', targetUid).maybeSingle()`
- `deductHooPayBalance(amount)` -> `client.rpc('adjust_hoopay_balance', params: {'p_user_id': targetUid, 'p_delta': -amount})`
- `addHooPayBalance(amount)` -> `client.rpc('adjust_hoopay_balance', params: {'p_user_id': targetUid, 'p_delta': amount})`
- `sendNotification(...)` -> `client.from('notifications').insert({...})`
- `friendlyError(...)` -> ka qabo `AuthException` iyo `PostgrestException` halkii aad ka qaban lahayd `FirebaseAuthException` / `FirebaseException`.

> Markaad dhammayso abuurista `supabase_service.dart`, tirtir `lib/services/firebase_service.dart`.

---

## Tallaabada 6: Beddel Qoraallada Firestore -> Supabase ee Shaashadaha (`lib/auth/` & `lib/screens/`)

### Isbeddelka Guud ee Code-ka (Cheat Sheet)

| Firestore (Hadda) | Supabase (Cusub) |
|---|---|
| `FirebaseAuth.instance.currentUser?.uid` | `Supabase.instance.client.auth.currentUser?.id` |
| `FirebaseFirestore.instance.collection('events').snapshots()` | `Supabase.instance.client.from('events').stream(primaryKey: ['id'])` |
| `.where('creatorId', isEqualTo: uid).snapshots()` | `.from('events').stream(primaryKey: ['id']).eq('creator_id', uid)` |
| `.collection('events').doc(id).get()` | `.from('events').select().eq('id', id).maybeSingle()` |
| `.collection('events').add({...})` | `.from('events').insert({...}).select().single()` |
| `.collection('events').doc(id).update({...})` | `.from('events').update({...}).eq('id', id)` |
| `.collection('events').doc(id).delete()` | `.from('events').delete().eq('id', id)` |
| `FieldValue.serverTimestamp()` | Ka daa (PostgreSQL `default now()`) ama `DateTime.now().toUtc().toIso8601String()` |
| `Timestamp?` -> `.toDate()` | `DateTime.tryParse(row['created_at']?.toString() ?? '')` |
| `FieldValue.increment(1)` & `arrayUnion` | `await supabase.rpc('add_event_attendee', params: ...)` |

### Liiska Faylasha La Beddelayo

1. **`lib/auth/login_screen.dart`, `signup_screen.dart`, `forgot_password_screen.dart`**:
   - Beddel import-ka: `firebase_auth` & `firebase_service.dart` -> `supabase_flutter` & `supabase_service.dart`.
   - `on FirebaseAuthException catch (e)` -> `on AuthException catch (e)`.
   - `on FirebaseException catch (e)` -> `on PostgrestException catch (e)`.

2. **`lib/screens/create_invitation_sheet.dart`**:
   - Beddel magacyada columns-ka marka la dirayo `insert`/`update` (tusaale: `creatorId` -> `creator_id`, `vipCode` -> `vip_code`, `requiresApproval` -> `requires_approval`, iwm.).

3. **`lib/screens/home_screen.dart` & `lib/screens/marti_screen.dart`**:
   - `StreamBuilder<QuerySnapshot>` -> `StreamBuilder<List<Map<String, dynamic>>>`.
   - `doc.id` -> `row['id']` oo `row` hore ayuu `Map<String, dynamic>` u yahay.
   - `createdAt` sorting-ka ku beddel `DateTime.tryParse(...)`.

4. **`lib/screens/join_event_sheet.dart`**:
   - Raadinta koodhadhka (`vip_code`, `regular_code`, `private_code`, `id`, `personal_referral_code`) u beddel `.from('events').select().eq(...)`.
   - Marka la aqbalo toos (`!requiresApproval`), wac `supabase.rpc('add_event_attendee', ...)` halkii aad ka wici lahayd `FieldValue.increment` + `arrayUnion`.
   - Kordhinta `reinvited` u wac `supabase.rpc('increment_reinvited', ...)`.

5. **`lib/screens/event_detail_sheet.dart`, `guests_sheet.dart`, `global_requests_sheet.dart`, `my_reinvited_sheet.dart`**:
   - Stream-yada `requests` u beddel `supabase.from('requests').stream(primaryKey: ['id'])`.
   - Aqbalidda / Diidmada / Ka saarista martida u adeegso `update({'status': ...})` iyo `rpc('add_event_attendee')` / `rpc('remove_event_attendee')`.
   - Lacag bixinta (Withdrawal) ku beddel `SupabaseService.instance.addHooPayBalance(...)` + `rpc('record_event_withdrawal', ...)`.

6. **`lib/screens/notifications_screen.dart`**:
   - `StreamBuilder` ku beddel `.from('notifications').stream(primaryKey: ['id']).eq('recipient_id', user.id)`.
   - `Clear All`: `await supabase.from('notifications').delete().eq('recipient_id', user.id);` (hal query ah oo aan loop u baahnayn!).

7. **`lib/screens/profile_screen.dart`**:
   - Wallet card-ka: `supabase.from('users').stream(primaryKey: ['id']).eq('id', user.id)`.
   - Tirada `Created`: `.from('events').stream(primaryKey: ['id']).eq('creator_id', user.id)`.
   - Tirada `Attended`: `.from('events').stream(primaryKey: ['id'])` kadib ku shaandhee `attendee_ids` gudaha Dart (`(row['attendee_ids'] as List?)?.contains(user.id) == true`), ama samee RPC / view gaar ah.

8. **`lib/screens/scanner_screen.dart`**:
   - Hubinta QR code-ka (`events` & `requests`) iyo update-ka `is_scanned: true`, `scanned_at: DateTime.now().toUtc().toIso8601String()` u beddel `.from('events')` iyo `.from('requests')`.

---

## Tallaabada 7: Tijaabinta Ugu Dambeysa

1. Hubi inuusan jirin wax import ah oo Firebase ah oo haray:
   ```bash
   flutter analyze
   ```
2. Tirtir build-kii hore kadibna tijaabi app-ka:
   ```bash
   flutter clean
   flutter pub get
   flutter run
   ```
3. Hubi shaqooyinkan:
   - Sign Up (ma samaynayaa row gudaha `public.users` oo leh `$200` balance?)
   - Login & Logout & Reset Password
   - Create Event & Edit Event & Delete Event
   - Join Event (Free & Paid via HooPay)
   - Accept / Decline Guest & Notifications Realtime
   - QR Scanner Check-in & Referral sub-codes (`REF-...`)
   - HooPay Withdrawal
