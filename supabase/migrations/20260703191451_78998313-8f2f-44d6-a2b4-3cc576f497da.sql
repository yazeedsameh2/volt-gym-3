
CREATE POLICY "member_photos_local_read" ON storage.objects FOR SELECT USING (bucket_id = 'member-photos');
CREATE POLICY "member_photos_local_insert" ON storage.objects FOR INSERT WITH CHECK (bucket_id = 'member-photos');
CREATE POLICY "member_photos_local_update" ON storage.objects FOR UPDATE USING (bucket_id = 'member-photos') WITH CHECK (bucket_id = 'member-photos');
CREATE POLICY "member_photos_local_delete" ON storage.objects FOR DELETE USING (bucket_id = 'member-photos');
