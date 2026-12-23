BEGIN;
ALTER TABLE public.perfiles ADD COLUMN aprobado boolean NOT NULL DEFAULT true;
ALTER TABLE public.perfiles ALTER COLUMN aprobado SET DEFAULT false;
CREATE OR REPLACE FUNCTION public.ganpro_rol() RETURNS text
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=public AS $$
 SELECT rol FROM public.perfiles WHERE id=auth.uid() AND aprobado
$$;
CREATE OR REPLACE FUNCTION public.ganpro_crear_perfil() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
 PERFORM public.ganpro_lock();
 INSERT INTO public.perfiles(id,email,nombre,rol,aprobado)
 VALUES(NEW.id,NEW.email,coalesce(NEW.raw_user_meta_data->>'nombre',split_part(NEW.email,'@',1)),'asesor',false);
 RETURN NEW;
END $$;
CREATE OR REPLACE FUNCTION public.ganpro_last_admin() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
 IF OLD.rol='admin' AND OLD.aprobado AND
 (TG_OP='DELETE' OR NEW.rol<>'admin' OR NOT NEW.aprobado) AND
 (SELECT count(*) FROM public.perfiles WHERE rol='admin' AND aprobado)<=1
 THEN RAISE EXCEPTION 'GANPRO_LAST_ADMIN'; END IF;
 RETURN coalesce(NEW,OLD);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_crear_perfil(),public.ganpro_last_admin() FROM PUBLIC;
COMMIT;
