do $$
begin
  update sp_quiz.locations
     set latitude = 26.306240, longitude = -98.174249
   where id = 'eieab' and animation = 'duck';

  if not found then
    raise exception 'Expected the EIEAB duck stop in the SP catalog';
  end if;
end $$;
