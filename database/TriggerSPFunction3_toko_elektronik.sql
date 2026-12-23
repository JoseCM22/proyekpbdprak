DELIMITER $$
DROP TRIGGER trg_after_insert_detail_penerimaan;
CREATE TRIGGER trg_after_insert_det_penerimaan
AFTER INSERT ON detail_penerimaan
FOR EACH ROW
BEGIN
    DECLARE v_stok_sebelum INT DEFAULT 0;
    DECLARE v_stok_sesudah INT DEFAULT 0;

    -- 1. Ambil stok terakhir dari riwayat paling baru di kartu_stok
    SELECT COALESCE(stock, 0) INTO v_stok_sebelum
    FROM kartu_stok
    WHERE idbarang = NEW.barang_idbarang
    ORDER BY idkartu_stok DESC
    LIMIT 1;

    -- 2. Hitung stok akhir terbaru
    SET v_stok_sesudah = v_stok_sebelum + NEW.jumlah_terima;

    -- 3. Catat mutasi masuk ke kartu_stok
    INSERT INTO kartu_stok (
        jenis_transaksi,
        masuk,
        keluar,
        stock,
        created_at,
        idtransaksi,
        barang_idbarang
    ) VALUES (
        'P', -- atau 'PENERIMAAN' sesuai tipe kolom jenis_transaksi kamu
        NEW.jumlah_terima,
        0,
        v_stok_sesudah,
        NOW(),
        NEW.idpenerimaan,
        NEW.barang_idbarang
    );
END$$

DELIMITER ;

DROP TRIGGER IF EXISTS `t_insert_det_penerimaan`;
DELIMITER //
CREATE TRIGGER `t_insert_det_penerimaan` AFTER INSERT ON `detail_penerimaan` FOR EACH ROW BEGIN
	DECLARE var_stok_before INT;
	DECLARE var_stok_current INT;
	
	SET var_stok_before = f_cek_stok(NEW.barang_idbarang);
	SET var_stok_current = var_stok_before + NEW.jumlah_terima;
	
	INSERT INTO kartu_stok (jenis_transaksi, masuk, keluar, stock, created_at, idtransaksi, idbarang)
	VALUES ('M', NEW.jumlah_terima, 0, var_stok_current, NOW(), NEW.idpenerimaan, NEW.barang_idbarang);
END//
DELIMITER ;

CREATE OR REPLACE VIEW `vu_kartu_stok` AS 
SELECT 
    `k`.`idkartu_stok` AS `Kartu Stok ID`,
    `k`.`created_at` AS `Created at`,
    `b`.`nama` AS `Nama Barang`,
    (CASE `k`.`jenis_transaksi` 
        WHEN 'M' THEN 'Penerimaan' 
        WHEN 'K' THEN 'Penjualan' 
        ELSE 'Lainnya' 
    END) AS `Transaksi`,
    `k`.`idtransaksi` AS `Transaksi ID`,
    `k`.`masuk` AS `Masuk`,
    `k`.`keluar` AS `Keluar`,
    `k`.`stock` AS `Stock` 
FROM `kartu_stok` `k` 
JOIN `barang` `b` ON `k`.`idbarang` = `b`.`idbarang`;

DROP TRIGGER IF EXISTS `t_insert_det_penjualan`;
DELIMITER //
CREATE TRIGGER `t_insert_det_penjualan` AFTER INSERT ON `detail_penjualan` FOR EACH ROW BEGIN
	DECLARE var_stok_before INT;
	DECLARE var_stok_current INT;
	
	SET var_stok_before = f_cek_stok(NEW.idbarang);
	SET var_stok_current = var_stok_before - NEW.jumlah;
	
	INSERT INTO kartu_stok (jenis_transaksi, masuk, keluar, stock, created_at, idtransaksi, idbarang)
	VALUES ('K', 0, NEW.jumlah, var_stok_current, NOW(), NEW.penjualan_idpenjualan, NEW.idbarang);
END//
DELIMITER ;