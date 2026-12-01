create or replace function sp_quiz.require_fix(lid text, latitude double precision,longitude double precision,
 accuracy_meters double precision,fix_at timestamptz) returns void language plpgsql set search_path='' as $$
declare l sp_quiz.locations;
begin
 select * into l from sp_quiz.locations where id=lid;
 if l.id is null or not l.enabled then raise exception 'This quiz location is unavailable.' using errcode='PT409'; end if;
 if latitude is null or longitude is null or not(latitude between -90 and 90) or not(longitude between -180 and 180)
 or accuracy_meters is null or not(accuracy_meters between 0 and 15) or fix_at is null
 or fix_at>clock_timestamp()+interval '2 seconds' or fix_at<clock_timestamp()-interval '10 seconds' then
  raise exception 'A fresh, accurate GPS position is required.' using errcode='42501'; end if;
 -- Same center and spherical radius as the Flutter quiz distance check.
 if 2 * 6378137.0 * asin(sqrt(least(1.0,
      power(sin(radians(latitude - 26.30546) / 2), 2)
      + cos(radians(26.30546)) * cos(radians(latitude))
      * power(sin(radians(longitude + 98.17525) / 2), 2)))) > 50000 then
   raise exception 'Quiz stops are playable within 50 km of the Edinburg campus.' using errcode='42501';
 end if;
end $$;
