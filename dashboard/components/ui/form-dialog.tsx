'use client';

import { useActionState, useEffect, useRef, useState, startTransition } from 'react';
import { useRouter } from 'next/navigation';
import { X } from 'lucide-react';
import type {ActionState} from '@/lib/commands/result';
import {ActionMessage} from './action-state';
export type {ActionState} from '@/lib/commands/result';
export {ActionMessage} from './action-state';
import { Button, type ButtonProps } from './button';

type Accion = (prev: ActionState, formData: FormData) => Promise<ActionState>;

/** useActionState + refresco de la pantalla cuando la acción termina bien. */
export function useAccion(action: Accion,localError=false) {
  const router = useRouter();
  const commandKey=useRef<string|null>(null);
  const operationAt=useRef<number|null>(null);
  const [state, formAction, pending] = useActionState(async(prev:ActionState,form:FormData)=>{
    commandKey.current??=crypto.randomUUID();
    operationAt.current??=Date.now();
    form.set('_commandKey',commandKey.current);
    form.set('_operationAt',String(operationAt.current));
    try {const result=await action(prev,form);if(result.ok){commandKey.current=null;operationAt.current=null;}return result;}
    catch {return {error:'No pudimos completar la operación. Intentá nuevamente más tarde.'};}
  }, {});
  const last = useRef(state);
  useEffect(() => {
    if (state !== last.current && state.ok) router.refresh();
    if(state !== last.current && state.error && !localError)window.dispatchEvent(new CustomEvent('ganpro:action-error',{detail:state}));
    last.current = state;
  }, [state, router,localError]);
  return [state, formAction, pending] as const;
}

/**
 * Botón que abre un panel con un formulario conectado a una Server Action.
 * Se cierra solo cuando la acción devuelve ok.
 */
export function FormDialog({
  title,
  description,
  trigger,
  triggerVariant = 'default',
  action,
  children,
  submitLabel = 'Guardar',
  disabled,onSuccess,
}: {
  title: string;
  description?: string;
  trigger: React.ReactNode;
  triggerVariant?: ButtonProps['variant'];
  action: Accion;
  children: React.ReactNode;
  submitLabel?: string;
  disabled?: boolean;onSuccess?:()=>void;
}) {
  const [open, setOpen] = useState(false);
  const [formRevision,setFormRevision] = useState(0);
  const [state, formAction, pending] = useAccion(action,true);
  const lastState = useRef(state);
  const allowReset = useRef(false);

  useEffect(() => {
    if (state !== lastState.current && state.ok) {setOpen(false);setFormRevision(value=>value+1);onSuccess?.();}
    lastState.current = state;
  }, [state,onSuccess]);

  const dialogRef = useRef<HTMLDialogElement>(null);
  const triggerRef = useRef<HTMLDivElement>(null);
  useEffect(() => {
    const dialog = dialogRef.current;
    if (open && dialog && !dialog.open) dialog.showModal();
    if (!open && dialog?.open) {
      dialog.close();
      triggerRef.current?.querySelector('button')?.focus();
    }
  }, [open]);
  useEffect(() => {
    if (state.error) dialogRef.current?.querySelector<HTMLElement>('[aria-invalid="true"], [role="alert"]')?.focus();
    if (state.ok) {allowReset.current = true; dialogRef.current?.querySelector('form')?.reset(); allowReset.current = false;}
  }, [state]);

  return (
    <>
      <div ref={triggerRef}>
        <Button variant={triggerVariant} size="sm" aria-haspopup="dialog"
          onClick={() => setOpen(true)} disabled={disabled}>{trigger}</Button>
      </div>
      <dialog ref={dialogRef} aria-label={title}
        onKeyDown={event=>{
          if(event.key!=='Tab')return;
          const controls=[...event.currentTarget.querySelectorAll<HTMLElement>('button,input,select,textarea,a[href],[tabindex="0"]')].filter(control=>!control.hasAttribute('disabled')&&control.getClientRects().length>0);
          const first=controls[0],last=controls[controls.length-1];
          if(event.shiftKey&&document.activeElement===first){event.preventDefault();last?.focus();}
          if(!event.shiftKey&&document.activeElement===last){event.preventDefault();first?.focus();}
        }}
        onCancel={event => { event.preventDefault(); if (!pending) setOpen(false); }}
        className="m-auto max-h-[90dvh] w-[calc(100%-2rem)] max-w-lg overflow-y-auto rounded-lg border bg-card p-5 text-foreground shadow-xl backdrop:bg-black/40">
        <div className="mb-4 flex items-start justify-between gap-4">
          <div>
            <h2 className="text-base font-semibold">{title}</h2>
            {description && <p className="mt-1 text-sm text-muted-foreground">{description}</p>}
          </div>
          <button type="button" disabled={pending} onClick={() => setOpen(false)}
            className="rounded-md p-1 hover:bg-muted" aria-label="Cerrar"><X className="h-4 w-4" /></button>
        </div>
        <form key={formRevision} onReset={event => {if (!allowReset.current) event.preventDefault();}} aria-busy={pending} onSubmit={event=>{event.preventDefault();const data=new FormData(event.currentTarget);startTransition(()=>formAction(data));}} className="flex flex-col gap-4">
          {children}
          <ActionMessage state={state}/>
          <div className="flex justify-end gap-2">
            <Button disabled={pending} type="button" variant="outline" onClick={() => setOpen(false)}>Cerrar y conservar</Button>
            <Button type="submit" disabled={pending}>{pending ? 'Guardando…' : submitLabel}</Button>
          </div>
        </form>
      </dialog>
      {!open && state.ok && <ActionMessage state={state}/>}
    </>
  );
}
