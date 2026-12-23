import type {QueueItem} from '@store/scanStore';
/** A later lookup may add animals while persistence is pending; only captured recipients finish. */
export function completeTreatmentCapture(queue: QueueItem[], capturedIds: string[]): QueueItem[] {
  const captured = new Set(capturedIds);
  return queue.map(item => item.animalId && captured.has(item.animalId) ? {...item, status: 'processed'} : item);
}
