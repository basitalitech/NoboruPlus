---Backward-compatible ChapterSaver facade delegating to ChapterDownloader & MangaImporter
ChapterSaver = {
	getKey = ChapterDownloader.getKey,
	update = ChapterDownloader.update,
	downloadChapter = ChapterDownloader.downloadChapter,
	importManga = MangaImporter.importManga,
	is_download_running = ChapterDownloader.is_download_running,
	stopList = ChapterDownloader.stopList,
	stop = ChapterDownloader.stop,
	stopByListItem = ChapterDownloader.stopByListItem,
	delete = ChapterDownloader.delete,
	removeByKeyUnsafe = ChapterDownloader.removeByKeyUnsafe,
	getDownloadingList = ChapterDownloader.getDownloadingList,
	clearDownloadingList = ChapterDownloader.clearDownloadingList,
	check = ChapterDownloader.check,
	is_downloading = ChapterDownloader.is_downloading,
	getChapter = ChapterDownloader.getChapter,
	save = ChapterDownloader.save,
	load = ChapterDownloader.load,
	setKey = ChapterDownloader.setKey,
	clear = ChapterDownloader.clear
}
