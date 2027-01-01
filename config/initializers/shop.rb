# Serve images through the app so that Cloud Storage needs no signed URLs.
Rails.application.config.active_storage.resolve_model_to_route = :rails_storage_proxy
