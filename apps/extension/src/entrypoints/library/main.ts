// The library page (spec §9.1.1): every save in a full tab, to browse, filter, read, and edit.

import { LibraryPage } from '../../library/page.ts';
import { platform } from '../../platform/index.ts';

void new LibraryPage(platform.library).start();
