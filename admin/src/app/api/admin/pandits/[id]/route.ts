import { NextRequest } from 'next/server';
import { savePandit } from '@/lib/pandit-admin';

export const PUT = async (request: NextRequest, { params }: { params: Promise<{ id: string }> }) => savePandit(request, (await params).id);
