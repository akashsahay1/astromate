import { NextRequest, NextResponse } from 'next/server';
import { UploadService } from '@/lib/upload-service';
import { sellerAuth, fail, baseUrl } from '@/lib/seller';

// Seller app: upload one product image (multipart field "file"). Returns the media_id to put in image_id / images[].
export const runtime = 'nodejs';

export async function POST(request: NextRequest) {
  const auth = await sellerAuth(request);
  if ('res' in auth) return auth.res;
  const form = await request.formData().catch(() => null);
  const file = form?.get('file');
  if (!(file instanceof File) || !file.size) return fail(400, 'NO_FILE', 'Send the image as multipart form field "file"');

  const r = await UploadService.uploadFile({ file, fileType: 'product_image', uploadedBy: String(auth.seller.user_id) });
  if (!r.success || !r.file_id) return fail(400, 'UPLOAD_FAILED', r.error || 'Upload failed');
  return NextResponse.json({ success: true, data: { media_id: r.file_id, url: `${baseUrl(request)}${r.file_path}` } }, { status: 201 });
}
