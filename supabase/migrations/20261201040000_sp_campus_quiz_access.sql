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
 -- Keep the campus boundary from assets/campus/boundary.geojson.
 if not (polygon '((-98.17367302666642,26.310428100001538),(-98.1737189,26.3101332),(-98.1734122,26.3100927),(-98.1731637,26.3099816),(-98.1730344,26.3099556),(-98.1730975,26.3095139),(-98.1722654,26.3093831),(-98.1723195,26.3090361),(-98.1723245,26.3090042),(-98.1711929,26.3088259),(-98.1710415,26.3096637),(-98.1689851,26.3093714),(-98.1690559,26.3089239),(-98.1691117,26.3085576),(-98.167878,26.3083667),(-98.1677404,26.3091985),(-98.1668175,26.3090557),(-98.1669701,26.3082299),(-98.1680894,26.3083929),(-98.1682845,26.3072851),(-98.1677017,26.3072012),(-98.1680445,26.3052072),(-98.168388,26.3042377),(-98.1687783,26.3038635),(-98.1688418,26.3034891),(-98.1688972,26.3034572),(-98.1689352,26.3034174),(-98.1689683,26.3033609),(-98.1691061,26.3025209),(-98.1724897,26.3030703),(-98.1728368,26.3031501),(-98.1781325,26.3039297),(-98.1776087,26.3071055),(-98.181335,26.3076647),(-98.18155999204694,26.30769848517073),(-98.18498,26.30718),(-98.18531,26.30927),(-98.18131152777889,26.309870755678542),(-98.1810878,26.3111961),(-98.1770044,26.3106015),(-98.17699987878859,26.310600877737798),(-98.17642,26.3148),(-98.1743,26.31448),(-98.17448,26.31362),(-98.1732,26.31343),(-98.17324983517943,26.313113738284297),(-98.1729084,26.3130718),(-98.1730693,26.3122351),(-98.17338094806323,26.31228167575262),(-98.17348171605857,26.31164218655138),(-98.1734656,26.3116396),(-98.17364314031482,26.310617763386677),(-98.17367302666642,26.310428100001538))' @> point(longitude,latitude)) then
  raise exception 'A confirmed on-campus GPS fix is required.' using errcode='42501'; end if;
end $$;
