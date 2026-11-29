-- Herhaalbare functie-update na de introductie van planner20_shifts.archived_at.

create or replace function public.planner20_validate_shift_assignment_statement()
returns trigger
language plpgsql
security invoker
set search_path = pg_catalog, pg_temp
as $shift_assignment_statement_validator$
begin
  if exists (
    select 1
    from new_rows as changed_shift
    join public.planner20_shifts as existing_shift
      on existing_shift.employee_id = changed_shift.employee_id
     and existing_shift.id <> changed_shift.id
     and existing_shift.week_number = changed_shift.week_number
     and existing_shift.year = changed_shift.year
     and existing_shift.day_of_week = changed_shift.day_of_week
     and existing_shift.archived_at is null
    where changed_shift.employee_id is not null
      and changed_shift.archived_at is null
      and lower(trim(changed_shift.shift_type)) not in ('verlof', 'vakantie', 'verzuim')
      and lower(trim(existing_shift.shift_type)) not in ('verlof', 'vakantie', 'verzuim')
      and (
        existing_shift.full_day = 1
        or changed_shift.full_day = 1
        or existing_shift.start_time is null
        or existing_shift.end_time is null
        or changed_shift.start_time is null
        or changed_shift.end_time is null
        or (
          existing_shift.start_time < changed_shift.end_time
          and existing_shift.end_time > changed_shift.start_time
        )
      )
  ) then
    raise exception using
      errcode = 'P0001',
      message = 'planner20_shift_overlap';
  end if;

  if exists (
    select 1
    from new_rows as changed_shift
    join public.planner20_leave_requests as leave_request
      on leave_request.employee_id = changed_shift.employee_id
     and leave_request.status = 'approved'
    where changed_shift.employee_id is not null
      and changed_shift.archived_at is null
      and lower(trim(changed_shift.shift_type)) not in ('verlof', 'vakantie', 'verzuim')
      and case lower(changed_shift.day_of_week)
        when 'maandag' then 1
        when 'dinsdag' then 2
        when 'woensdag' then 3
        when 'donderdag' then 4
        when 'vrijdag' then 5
        when 'zaterdag' then 6
        when 'zondag' then 7
        else null
      end is not null
      and to_date(
        format(
          '%s-%s-%s',
          changed_shift.year,
          lpad(changed_shift.week_number::text, 2, '0'),
          case lower(changed_shift.day_of_week)
            when 'maandag' then 1
            when 'dinsdag' then 2
            when 'woensdag' then 3
            when 'donderdag' then 4
            when 'vrijdag' then 5
            when 'zaterdag' then 6
            when 'zondag' then 7
          end
        ),
        'IYYY-IW-ID'
      ) between leave_request.start_date and leave_request.end_date
  ) then
    raise exception using
      errcode = 'P0001',
      message = 'planner20_shift_approved_leave';
  end if;

  return null;
end
$shift_assignment_statement_validator$;
